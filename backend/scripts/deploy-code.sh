#!/usr/bin/env bash
# Builds both Lambdas and applies the code stack from the laptop
# (docs/runbooks/deploy.md). Terraform still asks for approval.
# Extra arguments go to `terraform apply`, e.g. -var kill_switch_threshold=10.
#
# The deploy never changes the backup Lambda's concurrency (D5). If the kill
# switch is on, the function stays stopped and this script says so.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
cd "$here"

cargo test --workspace --locked
cargo lambda build --release --arm64 --output-format zip

terraform -chdir=infra/code apply "$@"

fn="$(terraform -chdir=infra/code output -raw backup_function_name)"
reserved="$(aws lambda get-function-concurrency --function-name "$fn" \
  --query ReservedConcurrentExecutions --output text)"
if [[ "$reserved" == "0" ]]; then
  echo
  echo "WARNING: $fn is stopped by the kill switch (reserved concurrency 0)."
  echo "The deploy succeeded and left it stopped. To re-enable, follow"
  echo "docs/runbooks/kill-switch.md."
fi
