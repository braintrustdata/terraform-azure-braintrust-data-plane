#!/usr/bin/env python3
"""In-cluster Azure runtime probe; never logs credentials or secret contents."""
import datetime
import email.utils
import json
import os
from pathlib import Path
import socket
import ssl
import urllib.parse
import urllib.request
import uuid


def request(url, method="GET", data=None, headers=None):
    req = urllib.request.Request(url, data=data, headers=headers or {}, method=method)
    with urllib.request.urlopen(req, timeout=45) as response:
        return response.status, response.read()


def read_resp(stream):
    kind = stream.read(1)
    line = stream.readline().removesuffix(b"\r\n")
    if kind == b"+":
        return line
    if kind == b"-":
        raise RuntimeError("Redis command failed")
    if kind == b":":
        return int(line)
    if kind == b"$":
        size = int(line)
        if size < 0:
            return None
        value = stream.read(size)
        if stream.read(2) != b"\r\n":
            raise RuntimeError("Malformed Redis response")
        return value
    if kind == b"*":
        return [read_resp(stream) for _ in range(int(line))]
    raise RuntimeError("Unexpected Redis response")


def redis_command(connection, stream, *parts):
    encoded = [str(part).encode() for part in parts]
    command = b"*%d\r\n" % len(encoded)
    command += b"".join(b"$%d\r\n" % len(part) + part + b"\r\n" for part in encoded)
    connection.sendall(command)
    return read_resp(stream)


def probe():
    checks = []
    stage = "secret-mounts"
    prefix = "bt-azure-check-" + uuid.uuid4().hex
    secret_dir = Path(os.environ.get("SECRET_MOUNT_PATH", "/mnt/secrets-store"))
    try:
        for name in ["postgres-connection-string", "redis-connection-string", "brainstore-license-key", "function-secret-key", "azure-storage-connection-string"]:
            if not (secret_dir / name).is_file() or (secret_dir / name).stat().st_size == 0:
                raise RuntimeError("Required mounted secret missing or empty")
        checks.append("key-vault-secret-mounts")
        stage = "workload-identity"
        assertion = Path(os.environ["AZURE_FEDERATED_TOKEN_FILE"]).read_text()
        payload = urllib.parse.urlencode({"client_id": os.environ["AZURE_CLIENT_ID"], "scope": "https://storage.azure.com/.default", "grant_type": "client_credentials", "client_assertion_type": "urn:ietf:params:oauth:client-assertion-type:jwt-bearer", "client_assertion": assertion}).encode()
        _, body = request("https://login.microsoftonline.com/" + os.environ["AZURE_TENANT_ID"] + "/oauth2/v2.0/token", "POST", payload, {"Content-Type": "application/x-www-form-urlencoded"})
        token = json.loads(body)["access_token"]
        checks.append("federated-storage-token")
        stage = "blob-io"
        account = os.environ["AZURE_STORAGE_ACCOUNT_NAME"]
        for container in ["brainstore", "responses", "code-bundles"]:
            url = f"https://{account}.blob.core.windows.net/{container}/qualification/{prefix}.txt"
            headers = {"Authorization": "Bearer " + token, "x-ms-version": "2023-11-03", "x-ms-date": email.utils.formatdate(usegmt=True)}
            created = False
            try:
                request(url, "PUT", prefix.encode(), {**headers, "x-ms-blob-type": "BlockBlob"})
                created = True
                _, body = request(url, headers=headers)
                if body != prefix.encode():
                    raise RuntimeError("Blob round-trip mismatch")
            finally:
                if created:
                    request(url, "DELETE", headers=headers)
            checks.append("blob-round-trip-and-delete:" + container)
        stage = "redis"
        url = urllib.parse.urlsplit((secret_dir / "redis-connection-string").read_text())
        if url.scheme != "rediss" or not url.password:
            raise RuntimeError("Expected authenticated Redis over TLS")
        with socket.create_connection((url.hostname, url.port or 10000), timeout=30) as raw:
            with ssl.create_default_context().wrap_socket(raw, server_hostname=url.hostname) as connection:
                stream = connection.makefile("rb")
                password = urllib.parse.unquote(url.password)
                if url.username:
                    redis_command(connection, stream, "AUTH", urllib.parse.unquote(url.username), password)
                else:
                    redis_command(connection, stream, "AUTH", password)
                if redis_command(connection, stream, "PING") != b"PONG":
                    raise RuntimeError("Redis PING failed")
                keys = [prefix + "-a", prefix + "-b"]
                try:
                    redis_command(connection, stream, "MSET", keys[0], 10, keys[1], 20)
                    redis_command(connection, stream, "MULTI")
                    redis_command(connection, stream, "INCR", keys[0])
                    redis_command(connection, stream, "INCR", keys[1])
                    if redis_command(connection, stream, "EXEC") != [11, 21]:
                        raise RuntimeError("Redis transaction mismatch")
                    script = "return {redis.call('GET',KEYS[1]),redis.call('GET',KEYS[2])}"
                    if redis_command(connection, stream, "EVAL", script, 2, *keys) != [b"11", b"21"]:
                        raise RuntimeError("Redis multi-key script mismatch")
                finally:
                    redis_command(connection, stream, "DEL", *keys)
        checks += ["redis-tls-auth-ping", "redis-multi-key-transaction-and-lua", "redis-test-keys-deleted"]
        print(json.dumps({"status": "passed", "checks": checks}), flush=True)
        return 0
    except Exception as error:
        # Do not log request bodies, headers, connection strings, tokens, or secrets.
        print(json.dumps({"status": "failed", "stage": stage, "error_type": type(error).__name__, "passed_checks": checks}), flush=True)
        return 1


if __name__ == "__main__":
    raise SystemExit(probe())
