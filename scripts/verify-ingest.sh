#!/usr/bin/env bash
# Phase 1 acceptance check for the hot path: creates a throwaway IAM user,
# measures how long until its CreateUser event appears in the ingest queue,
# then deletes the user.
#
# Usage: scripts/verify-ingest.sh [timeout_seconds]   (default 300)
#
# Run before Vector is deployed (Phase 1): it scans the queue without deleting
# messages, but once Vector drains the queue, check ClickHouse instead.
# Creates and deletes one IAM user with no permissions or credentials.
set -euo pipefail

timeout_s="${1:-300}"
repo_root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"

queue_url="$("$repo_root/scripts/tf.sh" lab output -raw ingest_queue_url)"
user="secops-ingest-probe-$(date +%s)"

# shellcheck disable=SC2317 # invoked by the EXIT trap
cleanup() {
  if aws iam delete-user --user-name "$user" >/dev/null 2>&1; then
    echo "Deleted probe user ${user}."
  else
    echo "Probe user ${user} not deleted (it may not exist)." >&2
  fi
}
trap cleanup EXIT

start=$(date +%s)
aws iam create-user --user-name "$user" \
  --tags Key=lab:purpose,Value=ingest-probe >/dev/null
echo "Created ${user}; watching ${queue_url} for its CreateUser event (up to ${timeout_s}s)..."

# Received messages stay invisible for 30s and then return to the queue, so
# each poll sees messages not yet inspected. Nothing is deleted.
while (($(date +%s) - start < timeout_s)); do
  bodies="$(aws sqs receive-message --queue-url "$queue_url" \
    --max-number-of-messages 10 --wait-time-seconds 10 --visibility-timeout 30 \
    --query 'Messages[].Body' --output text)"
  if grep -q "$user" <<<"$bodies"; then
    echo "PASS: CreateUser for ${user} reached the queue after $(($(date +%s) - start))s."
    exit 0
  fi
done

echo "FAIL: no CreateUser event for ${user} within ${timeout_s}s." >&2
exit 1
