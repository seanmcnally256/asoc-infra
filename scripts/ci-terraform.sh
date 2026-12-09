#!/usr/bin/env bash
# Terraform in GitHub Actions (ADR-0007). Expects AWS credentials in the
# environment (from OIDC) and, for foundation, TF_VAR_alert_email.
#
# Usage:
#   scripts/ci-terraform.sh plan [--fail-on-changes]
#       Plan bootstrap, foundation and lab without taking the state lock, and
#       write a Markdown summary to $PLAN_SUMMARY (default plan.md). With
#       --fail-on-changes (the drift check), exit 2 if any stack has changes.
#   scripts/ci-terraform.sh apply
#       Refuse if bootstrap has changes (it is applied by hand), then plan and
#       apply foundation, then lab, each from a saved plan.
#
# Output written to the summary is redacted: the account ID and the alert
# email never appear in it, because this repository's logs are public.
set -euo pipefail

mode="${1:-}"
fail_on_changes=false
[[ "${2:-}" == "--fail-on-changes" ]] && fail_on_changes=true

repo_root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
tf="$repo_root/scripts/tf.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

account_id="$(aws sts get-caller-identity --query Account --output text)"
echo "::add-mask::${account_id}"
[[ -n "${TF_VAR_alert_email:-}" ]] && echo "::add-mask::${TF_VAR_alert_email}"

redact() {
  local s
  s="$(sed "s/${account_id}/<account>/g")"
  if [[ -n "${TF_VAR_alert_email:-}" ]]; then
    s="${s//"$TF_VAR_alert_email"/<alert-email>}"
  fi
  printf '%s\n' "$s"
}

init() {
  "$tf" "$1" init -input=false -no-color >"$work/$1.init.log" 2>&1 || {
    redact <"$work/$1.init.log" >&2
    return 1
  }
}

# Runs a plan and echoes 0 (no changes), 1 (error) or 2 (changes).
plan() {
  local stack="$1"
  shift
  local rc=0
  "$tf" "$stack" plan -input=false -no-color -detailed-exitcode "$@" \
    >"$work/$stack.plan.log" 2>&1 || rc=$?
  echo "$rc"
}

case "$mode" in
  plan)
    summary="${PLAN_SUMMARY:-plan.md}"
    overall=0
    {
      echo "<!-- terraform-plan -->"
      echo "## Terraform plan"
      echo
      echo "Commit \`${GITHUB_SHA:-local}\`. Merging to \`main\` applies **foundation** and **lab**; **bootstrap** changes need a manual, Owner-approved apply (ADR-0007)."
      echo
    } >"$summary"

    for stack in bootstrap foundation lab; do
      if ! init "$stack"; then
        rc=1
        echo "init failed" >"$work/$stack.plan.log"
      else
        rc="$(plan "$stack" -lock=false)"
      fi
      log="$(redact <"$work/$stack.plan.log")"
      echo "::group::plan ${stack}"
      printf '%s\n' "$log"
      echo "::endgroup::"

      case "$rc" in
        0) status="no changes" ;;
        2) status="$(grep -E '^Plan: ' <<<"$log" | tail -1)"
           grep -qE ' [1-9][0-9]* to destroy' <<<"$status" && status="⚠️ ${status}" ;;
        *) status="❌ plan failed" ;;
      esac
      ((rc == 1)) && overall=1
      ((rc == 2 && overall == 0)) && overall=2

      # Keep the comment under GitHub's size limit.
      body="$(grep -vE '^(Acquiring|Releasing|Refreshing state|Reading|Read complete)' <<<"$log" || true)"
      if ((${#body} > 18000)); then
        body="${body:0:18000}"$'\n'"... (truncated; the full plan is in the job log)"
      fi
      {
        echo "<details><summary><b>${stack}</b>: ${status}</summary>"
        echo
        echo '```'
        printf '%s\n' "$body"
        echo '```'
        echo "</details>"
        echo
      } >>"$summary"
    done

    ((overall == 1)) && exit 1
    if $fail_on_changes && ((overall == 2)); then
      echo "::error::Drift: AWS differs from main. See the plan summary."
      exit 2
    fi
    exit 0
    ;;

  apply)
    init bootstrap
    rc="$(plan bootstrap -lock=false)"
    if [[ "$rc" != 0 ]]; then
      redact <"$work/bootstrap.plan.log"
      echo "::error::bootstrap has changes or failed to plan. It is applied by hand (ADR-0007); nothing was applied."
      exit 1
    fi

    for stack in foundation lab; do
      init "$stack"
      rc="$(plan "$stack" -out=tfplan)"
      redact <"$work/$stack.plan.log"
      case "$rc" in
        0) echo "${stack}: no changes" ;;
        2) echo "::group::apply ${stack}"
           "$tf" "$stack" apply -input=false -no-color tfplan 2>&1 | redact
           echo "::endgroup::" ;;
        *) echo "::error::${stack} plan failed; stopping."
           exit 1 ;;
      esac
    done
    ;;

  *)
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
    exit 2
    ;;
esac
