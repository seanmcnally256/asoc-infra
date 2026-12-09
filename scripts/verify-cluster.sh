#!/usr/bin/env bash
# Phase 2 acceptance check: Flux is in sync and the cluster's network baseline
# holds (default deny, DNS only, no pod reaches the instance metadata service).
#
# Usage: scripts/verify-cluster.sh
#
# Sends scripts/remote/cluster-checks.sh to the node with SSM Run Command and
# prints its report. The checks start short-lived probe pods and delete them.
# Needs the AWS CLI and your AWS credentials; the node must be running.
set -euo pipefail

node_name="${NODE_NAME:-asoc-k3s-01}"
repo_root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"

instance_id="$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=${node_name}" "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].InstanceId' --output text)"
if [[ -z "$instance_id" || "$instance_id" == "None" ]]; then
  echo "No running instance named ${node_name}. Start it with: scripts/node.sh up" >&2
  exit 1
fi

# Ship the script base64-encoded so no quoting survives into the command.
payload="$(base64 -w0 <"$repo_root/scripts/remote/cluster-checks.sh")"
command_id="$(aws ssm send-command \
  --instance-ids "$instance_id" \
  --document-name AWS-RunShellScript \
  --comment "asoc verify-cluster" \
  --parameters "commands=[\"echo ${payload} | base64 -d | bash\"],executionTimeout=[\"900\"]" \
  --query 'Command.CommandId' --output text)"
echo "Running cluster checks on ${node_name} (${instance_id})..."

status=Pending
while [[ "$status" == Pending || "$status" == InProgress || "$status" == Delayed ]]; do
  sleep 5
  status="$(aws ssm get-command-invocation --command-id "$command_id" --instance-id "$instance_id" \
    --query Status --output text 2>/dev/null || echo Pending)"
done

aws ssm get-command-invocation --command-id "$command_id" --instance-id "$instance_id" \
  --query StandardOutputContent --output text
[[ "$status" == Success ]]
