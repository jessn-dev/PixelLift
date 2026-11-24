#!/usr/bin/env bash
# Sends one SigV4-signed request to the backup Function URL with the current
# AWS SSO session (Epic 1b design, "Deploy and CI"). Synthetic data only.
#
#   scripts/signed-call.sh                       # POST contracts/upload/valid_upload.json
#   scripts/signed-call.sh POST path/to/body.json
#   scripts/signed-call.sh GET /v1/head          # any route; 404 in slice 0
#
# Needs: AWS_PROFILE set and `aws sso login` done; the code stack applied.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
method="${1:-POST}"
arg="${2:-$here/../contracts/upload/valid_upload.json}"

url="$(terraform -chdir="$here/infra/code" output -raw backup_url)"
url="${url%/}"
region="$(aws configure get region)"
eval "$(aws configure export-credentials --format env)"

common=(--silent --show-error --write-out '\nHTTP %{http_code}\n'
  --aws-sigv4 "aws:amz:${region}:lambda"
  --user "${AWS_ACCESS_KEY_ID}:${AWS_SECRET_ACCESS_KEY}"
  -H "x-amz-security-token: ${AWS_SESSION_TOKEN}"
  -H "x-pixellift-batch-id: cli-$(date +%s)")

if [[ "$method" == "POST" ]]; then
  curl "${common[@]}" -X POST -H 'content-type: application/json' \
    --data-binary "@${arg}" "${url}/v1/events"
else
  curl "${common[@]}" -X "$method" "${url}${arg}"
fi
