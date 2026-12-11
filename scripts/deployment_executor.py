#!/usr/bin/env python3
"""Run a command as an enrolled Deployment identity using renewable AWS OIDC.

This is a local executor, not an assignment broker. It never grants Azure roles.
Bootstrap outputs are trusted configuration. Child output is streamed, not
copied into evidence; callers must keep their own commands free of secret output.
"""

import argparse
import base64
import datetime as dt
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

AUDIENCE = "api://AzureADTokenExchange"


def claims(token):
    return json.loads(base64.urlsafe_b64decode(token.split(".")[1] + "==="))


def atomic_assertion(path, token):
    temporary = path.with_name(path.name + "." + uuid.uuid4().hex + ".tmp")
    try:
        with os.fdopen(os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as stream:
            stream.write(token)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def child_environment(identity, subscription, assertion_path):
    env = {key: value for key, value in os.environ.items()
           if not key.startswith(("ARM_", "AZURE_", "AWS_"))}
    env.update({
        "ARM_USE_OIDC": "true", "ARM_USE_CLI": "false", "ARM_USE_MSI": "false",
        "ARM_USE_AZUREAD": "true", "ARM_TENANT_ID": identity["tenant_id"],
        "ARM_SUBSCRIPTION_ID": subscription, "ARM_CLIENT_ID": identity["client_id"],
        "ARM_OIDC_TOKEN_FILE_PATH": str(assertion_path),
        "AZURE_TENANT_ID": identity["tenant_id"], "AZURE_CLIENT_ID": identity["client_id"],
        "AZURE_FEDERATED_TOKEN_FILE": str(assertion_path),
        "AZURE_AUTHORITY_HOST": "https://login.microsoftonline.com/",
        "AZURE_CONFIG_DIR": str(assertion_path.parent / "azure-cli"),
    })
    return env


class Source:
    def __init__(self, identity, profile):
        self.identity = identity
        self.profile = profile
        self.lock = threading.RLock()
        self.credentials = None
        self.credentials_expire = 0
        self.assertion = None
        self.assertion_expire = 0
        self.tokens = {}
        self.secrets = []

    def redact(self, value):
        value = str(value)
        for secret in self.secrets:
            value = value.replace(secret, "<redacted>")
        return re.sub(r"eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+", "<redacted-jwt>", value)

    def aws(self, service, operation, args, env, profile=False):
        command = ["aws", service, operation, "--region", "us-east-1", "--output", "json",
                   "--no-cli-pager", "--cli-connect-timeout", "10", "--cli-read-timeout", "30"]
        if profile and self.profile:
            command += ["--profile", self.profile]
        result = subprocess.run(command + args, env=env, capture_output=True, text=True, timeout=60)
        if result.returncode:
            raise RuntimeError(self.redact(result.stderr)[-1500:])
        return json.loads(result.stdout)

    def get(self, force=False):
        with self.lock:
            if not force and self.assertion_expire > time.time() + 60:
                return self.assertion
            env = {key: value for key, value in os.environ.items()
                   if not key.startswith(("ARM_", "AZURE_"))}
            if self.profile:
                for key in ("AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN", "AWS_PROFILE", "AWS_DEFAULT_PROFILE"):
                    env.pop(key, None)
            if self.credentials_expire < time.time() + 120:
                data = self.aws("sts", "assume-role", ["--role-arn", self.identity["subject"],
                    "--role-session-name", "azure-byoc-deployment", "--duration-seconds", "3600"], env, profile=True)
                self.credentials = data["Credentials"]
                self.credentials_expire = dt.datetime.fromisoformat(self.credentials["Expiration"].replace("Z", "+00:00")).timestamp()
                self.secrets.extend(self.credentials[key] for key in ("AccessKeyId", "SecretAccessKey", "SessionToken"))
            env.update(AWS_ACCESS_KEY_ID=self.credentials["AccessKeyId"],
                       AWS_SECRET_ACCESS_KEY=self.credentials["SecretAccessKey"],
                       AWS_SESSION_TOKEN=self.credentials["SessionToken"])
            data = self.aws("sts", "get-web-identity-token", ["--audience", AUDIENCE,
                "--duration-seconds", "300", "--signing-algorithm", "RS256", "--subject-mode", "AWSIdentity"], env)
            token = data["WebIdentityToken"]
            self.secrets.append(token)
            payload = claims(token)
            if payload["iss"] != self.identity["issuer"] or payload["sub"] != self.identity["subject"]:
                raise RuntimeError("AWS assertion differs from the trusted bootstrap binding")
            if AUDIENCE not in ([payload["aud"]] if isinstance(payload["aud"], str) else payload["aud"]):
                raise RuntimeError("AWS assertion has an unexpected exchange audience")
            self.assertion = token
            self.assertion_expire = payload["exp"]
            return token

    def azure(self, scope):
        with self.lock:
            cached = self.tokens.get(scope)
            if cached and cached[1] > time.time() + 60:
                return cached[0]
            form = urllib.parse.urlencode({
                "client_id": self.identity["client_id"], "grant_type": "client_credentials",
                "scope": scope, "client_assertion_type": "urn:ietf:params:oauth:client-assertion-type:jwt-bearer",
                "client_assertion": self.get(),
            }).encode()
            request = urllib.request.Request(
                "https://login.microsoftonline.com/" + self.identity["tenant_id"] + "/oauth2/v2.0/token",
                data=form, headers={"Content-Type": "application/x-www-form-urlencoded"})
            try:
                with urllib.request.urlopen(request, timeout=45) as response:
                    result = json.load(response)
            except urllib.error.HTTPError as error:
                raise RuntimeError("Entra exchange failed: HTTP " + str(error.code)) from None
            token = result["access_token"]
            self.secrets.append(token)
            payload = claims(token)
            if payload.get("oid", "").lower() != self.identity["principal_id"].lower() or payload.get("tid", "").lower() != self.identity["tenant_id"].lower():
                raise RuntimeError("Entra token does not match the trusted Deployment principal")
            self.tokens[scope] = (token, time.time() + int(result["expires_in"]))
            return token


class Journal:
    def __init__(self, directory, source, workload, upload=True):
        self.directory = directory
        self.source = source
        self.workload = workload
        self.upload = upload
        self.sequence = 0
        self.lock = threading.Lock()

    def emit(self, event, **details):
        with self.lock:
            self.sequence += 1
            row = {"at": dt.datetime.now(dt.timezone.utc).isoformat(), "operation_id": self.directory.name,
                   "sequence": self.sequence, "event": event, **details}
            raw = (json.dumps(row, sort_keys=True) + "\n").encode()
            with (self.directory / "events.jsonl").open("ab") as stream:
                os.chmod(stream.name, 0o600)
                stream.write(raw)
                stream.flush()
                os.fsync(stream.fileno())
            if self.upload:
                evidence = self.workload["evidence"]
                url = "https://" + evidence["storage_account_name"] + ".blob.core.windows.net/" + evidence["container_name"]
                url += "/" + self.directory.name + "/" + str(self.sequence).zfill(6) + ".json"
                request = urllib.request.Request(url, data=raw, method="PUT", headers={
                    "Authorization": "Bearer " + self.source.azure("https://storage.azure.com/.default"),
                    "x-ms-version": "2023-11-03", "x-ms-blob-type": "BlockBlob",
                    "If-None-Match": "*", "Content-Type": "application/json",
                })
                try:
                    with urllib.request.urlopen(request, timeout=45) as response:
                        if response.status != 201:
                            raise RuntimeError("Unexpected evidence upload status")
                except urllib.error.HTTPError as error:
                    raise RuntimeError("Evidence upload failed: HTTP " + str(error.code)) from None


def run(identity, workload, profile, directory, command, refresh_seconds=180, timeout=7200, upload=True):
    directory.mkdir(parents=True, mode=0o700, exist_ok=False)
    assertion = directory / "assertion.jwt"
    source = Source(identity, profile)
    journal = Journal(directory, source, workload, upload)
    stop = threading.Event()
    errors = []
    process = None
    thread = None
    interrupted = []
    previous = {}
    try:
        atomic_assertion(assertion, source.get())
        source.azure("https://management.azure.com/.default")
        journal.emit("credentials_ready", principal_id=identity["principal_id"],
                     assertion_expires_at=source.assertion_expire, security_acceptance="deferred")

        def refresh():
            while not stop.wait(refresh_seconds):
                try:
                    token = source.get(force=True)
                    if stop.is_set():
                        return
                    atomic_assertion(assertion, token)
                    journal.emit("assertion_renewed", expires_at=source.assertion_expire)
                except Exception as error:
                    errors.append(source.redact(error))
                    stop.set()

        thread = threading.Thread(target=refresh, daemon=True)
        thread.start()
        for signum in (signal.SIGINT, signal.SIGTERM):
            previous[signum] = signal.signal(signum, lambda number, frame: interrupted.append(number))
        journal.emit("command_started", executable=Path(command[0]).name)
        process = subprocess.Popen(command, env=child_environment(identity, workload["state_backend"]["subscription_id"], assertion), start_new_session=True)
        deadline = time.monotonic() + timeout
        while process.poll() is None:
            if errors or interrupted or time.monotonic() >= deadline:
                os.killpg(process.pid, signal.SIGINT)
                try:
                    process.wait(timeout=30)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
                    process.wait()
                if errors:
                    raise RuntimeError("Assertion renewal failed: " + errors[0])
                if interrupted:
                    raise RuntimeError("Deployment interrupted; inspect journal and Terraform state before retry")
                raise RuntimeError("Deployment command exceeded its timeout")
            stop.wait(1)
        journal.emit("command_finished", exit_code=process.returncode)
        return process.returncode
    except Exception as error:
        reason = source.redact(error)
        try:
            journal.emit("operation_failed", reason=reason)
        except Exception:
            pass  # emit writes the local durable record before attempting upload.
        raise RuntimeError(reason) from None
    finally:
        stop.set()
        if thread:
            thread.join(timeout=61)
        if process and process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
        assertion.unlink(missing_ok=True)
        for signum, handler in previous.items():
            signal.signal(signum, handler)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bootstrap-output", required=True)
    parser.add_argument("--workload", required=True)
    parser.add_argument("--aws-profile", help="Local profile; omit to use the trusted executor's ambient AWS credential chain")
    parser.add_argument("--journal-dir", required=True)
    parser.add_argument("--refresh-seconds", type=int, default=180)
    parser.add_argument("--timeout", type=int, default=7200)
    parser.add_argument("--local-journal-only", action="store_true")
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if not 15 <= args.refresh_seconds <= 240:
        parser.error("refresh-seconds must be between 15 and 240")
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("supply a command after --")
    values = json.loads(Path(args.bootstrap_output).read_text())
    values = {key: item["value"] if isinstance(item, dict) and "value" in item else item for key, item in values.items()}
    if args.workload not in values["workloads"]:
        parser.error("workload is not enrolled by the trusted bootstrap")
    directory = Path(args.journal_dir) / (dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "-" + uuid.uuid4().hex[:12])
    try:
        return run(values["deployment_identity"], values["workloads"][args.workload], args.aws_profile,
                   directory, command, args.refresh_seconds, args.timeout, not args.local_journal_only)
    except Exception as error:
        print("Deployment executor failed: " + str(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
