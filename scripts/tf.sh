#!/usr/bin/env bash
# Runs Terraform for one stack, wiring the foundation and lab stacks to the
# S3 state bucket created by the bootstrap stack.
#
# Usage: scripts/tf.sh <bootstrap|foundation|lab> <terraform command> [args...]
#   scripts/tf.sh foundation init
#   scripts/tf.sh foundation plan -out=tfplan
#   scripts/tf.sh foundation apply tfplan
#
# Uses your normal AWS credentials (e.g. AWS_PROFILE). The state bucket name is
# derived from the account ID, so it works from a fresh clone; set
# TF_STATE_BUCKET to override.
set -euo pipefail

usage() {
  sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

[[ $# -ge 2 ]] || usage
stack="$1"
shift

case "$stack" in
  bootstrap | foundation | lab) ;;
  *) usage ;;
esac

repo_root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
stack_dir="$repo_root/infra/terraform/$stack"
region="${AWS_REGION:-us-east-1}"
name_prefix="${NAME_PREFIX:-secops}"

if [[ "$1" == "init" && "$stack" != "bootstrap" ]]; then
  shift
  if [[ -z "${TF_STATE_BUCKET:-}" ]]; then
    account_id="$(aws sts get-caller-identity --query Account --output text)"
    TF_STATE_BUCKET="${name_prefix}-tfstate-${account_id}"
  fi
  exec terraform -chdir="$stack_dir" init \
    -backend-config="bucket=${TF_STATE_BUCKET}" \
    -backend-config="key=${stack}/terraform.tfstate" \
    -backend-config="region=${region}" \
    -backend-config="use_lockfile=true" \
    "$@"
fi

exec terraform -chdir="$stack_dir" "$@"
