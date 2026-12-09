#!/usr/bin/env bash
# Reports which tools this lab needs are installed, and their versions.
# Read-only: installs nothing, changes nothing, makes no network calls.
#
# Usage: scripts/doctor.sh
# Exit code: 0 if every tool needed now is present, 1 otherwise.
set -uo pipefail

# name | version command | needed from
tools=(
  "git|git --version|now"
  "aws|aws --version|now"
  "session-manager-plugin|session-manager-plugin --version|phase 1"
  "terraform|terraform version|now"
  "tflint|tflint --version|now"
  "pre-commit|pre-commit --version|now"
  "gitleaks|gitleaks version|via pre-commit"
  "shellcheck|shellcheck --version|via pre-commit"
  "yamllint|yamllint --version|via pre-commit"
  "docker|docker --version|optional"
  "kubectl|kubectl version --client|phase 2"
  "flux|flux version --client|phase 2"
  "sops|sops --version|phase 2"
  "age|age --version|phase 2"
  "gh|gh --version|phase 2"
  "trivy|trivy --version|optional"
  "uv|uv --version|secops-platform"
  "stratus|stratus version|phase 4"
)

missing_now=0
printf '%-24s %-8s %-16s %s\n' "TOOL" "STATUS" "NEEDED FROM" "VERSION"
for entry in "${tools[@]}"; do
  IFS='|' read -r name cmd when <<<"$entry"
  if command -v "$name" >/dev/null 2>&1; then
    read -ra argv <<<"$cmd"
    version="$("${argv[@]}" 2>&1 | head -n 1 | tr -s ' ')"
    printf '%-24s %-8s %-16s %s\n' "$name" "ok" "$when" "$version"
  else
    printf '%-24s %-8s %-16s %s\n' "$name" "MISSING" "$when" "-"
    [[ "$when" == "now" ]] && missing_now=$((missing_now + 1))
  fi
done

echo
if ((missing_now > 0)); then
  echo "$missing_now tool(s) needed now are missing. Install them with your package manager, then re-run."
  exit 1
fi
echo "All tools needed now are present."
