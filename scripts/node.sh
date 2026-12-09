#!/usr/bin/env bash
# Operates the k3s node through AWS APIs and SSM Session Manager.
# No inbound ports are open; everything goes over SSM.
#
# Usage: scripts/node.sh <command>
#   status       show the node's state
#   up           start the node and wait until it is running
#   down         stop the node (EBS is kept; compute and public IPv4 stop billing)
#   kubeconfig   fetch the admin kubeconfig to ~/.kube/secops.yaml
#   tunnel       forward localhost:6443 to the k3s API (leave it running)
#   shell        open an interactive shell on the node
#
# Needs the AWS CLI with the Session Manager plugin, and your AWS credentials.
# The node is found by its Name tag (default secops-k3s; set NODE_NAME).
set -euo pipefail

node_name="${NODE_NAME:-secops-k3s}"
local_port="${LOCAL_PORT:-6443}"
kubeconfig_path="${KUBECONFIG_PATH:-$HOME/.kube/secops.yaml}"

usage() {
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

instance_id() {
  local id
  id="$(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=${node_name}" \
    "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' --output text)"
  if [[ -z "$id" || "$id" == "None" ]]; then
    echo "No instance named ${node_name} found. Is the lab stack applied?" >&2
    exit 1
  fi
  if [[ "$id" == *[[:space:]]* ]]; then
    echo "More than one instance named ${node_name}: ${id}" >&2
    exit 1
  fi
  echo "$id"
}

state() {
  aws ec2 describe-instances --instance-ids "$1" \
    --query 'Reservations[0].Instances[0].State.Name' --output text
}

cmd_status() {
  local id
  id="$(instance_id)"
  echo "${node_name} (${id}): $(state "$id")"
}

cmd_up() {
  local id
  id="$(instance_id)"
  aws ec2 start-instances --instance-ids "$id" >/dev/null
  echo "Starting ${id}..."
  aws ec2 wait instance-running --instance-ids "$id"
  echo "Running. SSM may take a minute to register the agent."
}

cmd_down() {
  local id
  id="$(instance_id)"
  aws ec2 stop-instances --instance-ids "$id" >/dev/null
  echo "Stopping ${id}..."
  aws ec2 wait instance-stopped --instance-ids "$id"
  echo "Stopped."
}

# Streams the file over an SSM session rather than Run Command, so the
# credential is not kept in SSM command history.
cmd_kubeconfig() {
  local id raw
  id="$(instance_id)"
  raw="$(aws ssm start-session --target "$id" \
    --document-name AWS-StartNonInteractiveCommand \
    --parameters 'command=["sudo cat /etc/rancher/k3s/k3s.yaml"]')"

  mkdir -p "$(dirname "$kubeconfig_path")"
  umask 077
  printf '%s\n' "$raw" | tr -d '\r' |
    sed -n '/^apiVersion:/,$p' |
    sed '/^Exiting session/,$d' |
    sed "s#server: https://127.0.0.1:6443#server: https://127.0.0.1:${local_port}#" |
    sed -E 's/^([[:space:]-]*(name|cluster|user|current-context):) default$/\1 secops/' >"$kubeconfig_path"

  if ! grep -q '^apiVersion:' "$kubeconfig_path"; then
    rm -f "$kubeconfig_path"
    echo "Could not read the kubeconfig. Has k3s finished installing? (see /var/log/secops-bootstrap.log on the node)" >&2
    exit 1
  fi
  echo "Wrote ${kubeconfig_path}. In another terminal run: scripts/node.sh tunnel"
  echo "Then: export KUBECONFIG=${kubeconfig_path}; kubectl get nodes"
}

cmd_tunnel() {
  local id
  id="$(instance_id)"
  echo "Forwarding localhost:${local_port} -> ${id}:6443 (Ctrl-C to stop)"
  exec aws ssm start-session --target "$id" \
    --document-name AWS-StartPortForwardingSession \
    --parameters "portNumber=6443,localPortNumber=${local_port}"
}

cmd_shell() {
  exec aws ssm start-session --target "$(instance_id)"
}

[[ $# -eq 1 ]] || usage
case "$1" in
  status) cmd_status ;;
  up) cmd_up ;;
  down) cmd_down ;;
  kubeconfig) cmd_kubeconfig ;;
  tunnel) cmd_tunnel ;;
  shell) cmd_shell ;;
  *) usage ;;
esac
