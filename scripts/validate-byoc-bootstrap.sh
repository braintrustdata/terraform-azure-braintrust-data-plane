#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
paths=(modules/byoc-bootstrap examples/byoc-bootstrap examples/byoc-runtime-iam-fixture)

for path in "${paths[@]}"; do
  terraform -chdir="$repo_root/$path" fmt -check -recursive
  terraform -chdir="$repo_root/$path" init -backend=false -input=false
  terraform -chdir="$repo_root/$path" validate
done

# These are mocked configuration checks. They never authenticate to Azure and
# do not establish effective permissions, ABAC enforcement, or token exchange.
terraform -chdir="$repo_root/modules/byoc-bootstrap" test
terraform -chdir="$repo_root/examples/byoc-runtime-iam-fixture" test
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s "$repo_root/scripts/tests" -p "test_*.py"
