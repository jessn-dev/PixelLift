#!/usr/bin/env bash
# Sends one SigV4-signed request to the backup Function URL with the current
# AWS session (Epic 1b design, "Deploy and CI"). Synthetic data only.
#
#   scripts/signed-call.sh                       # POST contracts/upload/valid_upload.json
#   scripts/signed-call.sh POST path/to/body.json
#   scripts/signed-call.sh GET /v1/head          # any route
#   scripts/signed-call.sh POST /v1/device/claim '{"take_over":false}'
#   scripts/signed-call.sh POST /v1/device/claim @path/to/body.json
#
# A POST whose second argument starts with "/" is a route; the third argument
# is its body, inline JSON or @file (default `{}`).
#
# The device header (one active phone): set PIXELLIFT_DEVICE to a UUID to send
# `X-Pixellift-Device` on every call. A call to /v1/device/claim without it
# gets a new random UUID, printed so later calls can reuse it.
#
# In `cognito` mode every call from here gets 403 not_invited (no ID token);
# that 403 is the expected check (docs/runbooks/deploy.md).
#
# Needs: AWS_PROFILE set and `aws login` done; the code stack applied.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
method="${1:-POST}"
arg="${2:-$here/../contracts/upload/valid_upload.json}"

url="$(terraform -chdir="$here/infra/code" output -raw backup_url)"
url="${url%/}"
region="$(aws configure get region)"
eval "$(aws configure export-credentials --format env)"

device="${PIXELLIFT_DEVICE:-}"
if [[ -z "$device" && "$arg" == "/v1/device/claim" ]]; then
  device="$(uuidgen | tr '[:upper:]' '[:lower:]')"
  echo "PIXELLIFT_DEVICE=${device}" >&2
fi

common=(--silent --show-error --write-out '\nHTTP %{http_code}\n'
  --aws-sigv4 "aws:amz:${region}:lambda"
  --user "${AWS_ACCESS_KEY_ID}:${AWS_SECRET_ACCESS_KEY}"
  -H "x-amz-security-token: ${AWS_SESSION_TOKEN}"
  -H "x-pixellift-batch-id: cli-$(date +%s)")
if [[ -n "$device" ]]; then
  common+=(-H "x-pixellift-device: ${device}")
fi

if [[ "$method" == "POST" && "$arg" == /* ]]; then
  empty='{}'
  body="${3:-$empty}"
  curl "${common[@]}" -X POST -H 'content-type: application/json' \
    --data-binary "$body" "${url}${arg}"
elif [[ "$method" == "POST" ]]; then
  curl "${common[@]}" -X POST -H 'content-type: application/json' \
    --data-binary "@${arg}" "${url}/v1/events"
else
  curl "${common[@]}" -X "$method" "${url}${arg}"
fi
