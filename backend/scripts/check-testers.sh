#!/usr/bin/env bash
# Checks that the family tester list (backend/testers.tsv) matches the Cognito
# `invited` group and the alarm email subscriptions, and prints the TestFlight
# emails to compare by hand (docs/runbooks/family-testers.md). Changes nothing.
# Exit 0 when everything matches, 1 when something differs.
#
# Usage: AWS_PROFILE=pixellift AWS_REGION=us-east-2 scripts/check-testers.sh [list.tsv]
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
list="${1:-$here/testers.tsv}"
[[ -f "$list" ]] || { echo "No tester list at $list (copy testers.example.tsv)." >&2; exit 2; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Column $n of every data row (skips comments, the header and empty values).
column() { awk -F'\t' -v n="$1" '!/^#/ && $1 != "id" && NF && $n != "" { print $n }' "$list" | sort -u; }

status=0
compare() { # name, wanted file, actual file
  local missing extra
  missing="$(comm -23 "$2" "$3")"
  extra="$(comm -13 "$2" "$3")"
  if [[ -z "$missing$extra" ]]; then
    echo "$1: matches the list."
  else
    status=1
    if [[ -n "$missing" ]]; then printf '%s: in the list but missing:\n%s\n' "$1" "$missing"; fi
    if [[ -n "$extra" ]]; then printf '%s: present but not in the list:\n%s\n' "$1" "$extra"; fi
  fi
}

# 1. Cognito `invited` group, by username.
pool="$(terraform -chdir="$here/infra/data" output -raw user_pool_id)"
column 2 > "$tmp/want-invited"
aws cognito-idp list-users-in-group --user-pool-id "$pool" --group-name invited \
  --query 'Users[].Username' --output text | tr '\t' '\n' | sed '/^$/d' | sort -u > "$tmp/have-invited"
compare "Cognito invited" "$tmp/want-invited" "$tmp/have-invited"

# 2. Alarm email subscriptions on the pixellift-alarms topic (if it exists).
column 5 > "$tmp/want-alarms"
topic="$(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':pixellift-alarms')].TopicArn | [0]" --output text)"
if [[ "$topic" == "None" || -z "$topic" ]]; then
  : > "$tmp/have-alarms"
else
  aws sns list-subscriptions-by-topic --topic-arn "$topic" \
    --query "Subscriptions[?Protocol=='email'].Endpoint" --output text \
    | tr '\t' '\n' | sed '/^$/d' | sort -u > "$tmp/have-alarms"
fi
compare "Alarm emails" "$tmp/want-alarms" "$tmp/have-alarms"

# 3. TestFlight: no free API call here, so compare by hand in App Store Connect.
echo
echo "TestFlight (compare by hand: App Store Connect > TestFlight > the group):"
awk -F'\t' '!/^#/ && $1 != "id" && NF { printf "  %s  %s  (%s)\n", $4, $3, $1 }' "$list"

exit "$status"
