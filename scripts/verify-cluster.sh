#!/usr/bin/env bash
# Acceptance check: Flux is in sync, the cluster's network baseline holds
# (default deny, DNS only, no pod reaches the instance metadata service), and
# secrets and workload identity work (ADR-0011).
#
# Usage: scripts/verify-cluster.sh
#
# Runs scripts/remote/cluster-checks.sh on the node over an SSM session
# (AWS-StartNonInteractiveCommand), the same path as `node.sh kubeconfig`, and
# prints its report. The checks start short-lived probe pods and delete them.
# Needs the AWS CLI, the Session Manager plugin and your AWS credentials; the
# node must be running.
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

# The session runs the command without a shell and splits it on spaces, so
# the script travels base64-encoded and bash's brace expansion supplies the
# spaces: {echo,X} becomes "echo X".
payload="$(base64 -w0 <"$repo_root/scripts/remote/cluster-checks.sh")"
echo "Running cluster checks on ${node_name} (${instance_id})..."
report="$(aws ssm start-session --target "$instance_id" \
  --document-name AWS-StartNonInteractiveCommand \
  --parameters "{\"command\":[\"sudo bash -c {echo,${payload}}|{base64,-d}|bash\"]}" | tr -d '\r')"

# The session's exit status is not the script's, so the verdict comes from the
# report itself.
printf '%s\n' "$report" | sed -e '/^Starting session/d' -e '/^Exiting session/d'
grep -qx 'All checks passed.' <<<"$report"
