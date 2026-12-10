#!/usr/bin/env bash
# Runs ON the node (as root), sent by scripts/verify-cluster.sh over SSM Run Command.
# Checks that Flux is in sync and that the network baseline holds, using
# short-lived busybox probe pods. Prints PASS/FAIL lines; exits 1 on any failure.
# shellcheck disable=SC2317 # check functions are invoked indirectly (expect_ok, EXIT trap)
set -uo pipefail
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

probe_image="busybox:1.38.0-musl@sha256:80e38f9a1b39188b8bdb28879178edb322a4402b081a9aedda1924609decd6f6"
failed=0

result() { # result <ok:0|1> <description>
  if [[ "$1" == 0 ]]; then echo "PASS  $2"; else echo "FAIL  $2"; failed=1; fi
}

expect_ok() { # expect_ok <description> <command...>
  local desc="$1"
  shift
  "$@" >/dev/null 2>&1
  result $? "$desc"
}

# An endpoint counts as reachable if any HTTP response comes back, even an
# error (the metadata service answers 401 without a token). -S prints the
# response status line. Output is captured before matching: under pipefail,
# `wget ... | grep` would report wget's error status even when grep matches.
reachable() { # reachable <namespace> <pod> <url>
  local out
  out="$(kubectl -n "$1" exec "$2" -- wget -S -T 4 -O /dev/null "$3" 2>&1)"
  grep -q 'HTTP/' <<<"$out"
}

expect_reachable() { # expect_reachable <namespace> <pod> <url> <description>
  reachable "$1" "$2" "$3"
  result $? "$4"
}

expect_blocked() { # expect_blocked <namespace> <pod> <url> <description>
  ! reachable "$1" "$2" "$3"
  result $? "$4"
}

# A busybox pod that passes the restricted Pod Security Standard.
start_probe() { # start_probe <namespace> <pod> [command as a JSON list]
  local ns="$1" name="$2" cmd="${3:-[\"sleep\", \"600\"]}"
  kubectl -n "$ns" apply -f - >/dev/null <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: ${name}
  labels:
    app.kubernetes.io/name: asoc-probe
spec:
  restartPolicy: Never
  activeDeadlineSeconds: 600
  securityContext:
    runAsNonRoot: true
    runAsUser: 65534
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: probe
      image: ${probe_image}
      command: ${cmd}
      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities:
          drop: [ALL]
EOF
  kubectl -n "$ns" wait --for=condition=Ready "pod/${name}" --timeout=120s >/dev/null
}

cleanup() {
  kubectl delete pod -A -l app.kubernetes.io/name=asoc-probe --wait=false >/dev/null 2>&1 || true
  kubectl delete namespace asoc-probe-open --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "== Flux"
expect_ok "GitRepository flux-system is ready" \
  kubectl -n flux-system wait gitrepository/flux-system --for=condition=Ready --timeout=120s
for ks in flux-system infrastructure apps; do
  expect_ok "Kustomization ${ks} is ready" \
    kubectl -n flux-system wait "kustomization/${ks}" --for=condition=Ready --timeout=300s
done

echo "== Namespaces"
for ns in soc-ingest soc-data kagent soc-agents; do
  expect_ok "${ns} exists and enforces the restricted Pod Security Standard" \
    test "$(kubectl get namespace "$ns" -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}')" = restricted
done
# Rejected by Pod Security admission specifically, not by any other error.
privileged_pod_rejected() {
  local out
  out="$(kubectl -n soc-agents apply --dry-run=server -f - 2>&1 <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: asoc-privileged
spec:
  containers:
    - name: probe
      image: ${probe_image}
      securityContext:
        privileged: true
EOF
  )"
  grep -q 'violates PodSecurity "restricted' <<<"$out"
}
expect_ok "a privileged pod is rejected in soc-agents" privileged_pod_rejected

# "Blocked" only means something if the probe runs and can reach what it is
# allowed to, so each section starts with its probes and a positive control.
echo "== Network baseline (soc-agents probe)"
if start_probe soc-data asoc-probe-target '["httpd", "-f", "-p", "8080"]' &&
  start_probe soc-agents asoc-probe; then
  result 0 "probe pods started"
  target_ip="$(kubectl -n soc-data get pod asoc-probe-target -o jsonpath='{.status.podIP}')"
  expect_ok "cluster DNS resolves (control)" \
    kubectl -n soc-agents exec asoc-probe -- nslookup kubernetes.default.svc.cluster.local
  expect_blocked soc-agents asoc-probe "http://169.254.169.254/latest/meta-data/" \
    "instance metadata service is blocked"
  expect_blocked soc-agents asoc-probe "http://1.1.1.1/" "internet is blocked"
  expect_blocked soc-agents asoc-probe "http://10.43.0.1:443/" "Kubernetes API is blocked"
  expect_blocked soc-agents asoc-probe "http://${target_ip}:8080/" "a pod in another namespace is blocked"
else
  result 1 "probe pods started"
fi

echo "== Flux egress (flux-system probe)"
if start_probe flux-system asoc-probe; then
  expect_reachable flux-system asoc-probe "http://1.1.1.1/" "internet is reachable (control)"
  expect_blocked flux-system asoc-probe "http://169.254.169.254/latest/meta-data/" \
    "instance metadata service is blocked"
else
  result 1 "probe pod started"
fi

# Without any NetworkPolicy a pod does reach the metadata service, so the
# "blocked" results above come from the policies. It still cannot get a
# session token: IMDSv2's hop limit of 1 drops the token response before it
# reaches a pod (ADR-0011), so the node's credentials stay out of reach.
echo "== Control (temporary namespace with no policies)"
kubectl create namespace asoc-probe-open >/dev/null 2>&1
imds_token_reaches_pod() {
  local out
  out="$(kubectl -n asoc-probe-open exec asoc-probe -- sh -c \
    'printf "PUT /latest/api/token HTTP/1.1\r\nHost: 169.254.169.254\r\nX-aws-ec2-metadata-token-ttl-seconds: 60\r\nConnection: close\r\n\r\n" |
      nc -w 4 169.254.169.254 80' 2>&1)"
  grep -q 'HTTP/1.1 200' <<<"$out"
}
if start_probe asoc-probe-open asoc-probe; then
  expect_reachable asoc-probe-open asoc-probe "http://169.254.169.254/latest/meta-data/" \
    "instance metadata service is reachable without policies (control)"
  ! imds_token_reaches_pod
  result $? "a pod cannot obtain a metadata session token (hop limit 1)"
else
  result 1 "probe pod started"
fi

echo "== Secrets and workload identity"
expect_ok "SOPS key is loaded (flux-system/sops-age)" \
  kubectl -n flux-system get secret sops-age -o jsonpath='{.data.age\.agekey}'
expect_ok "cluster settings are loaded (flux-system/cluster-settings)" \
  test -n "$(kubectl -n flux-system get configmap cluster-settings -o jsonpath='{.data.ingest_role_arn}')"

issuer="$(kubectl get --raw /.well-known/openid-configuration |
  python3 -c 'import json, sys; print(json.load(sys.stdin)["issuer"])')"
signing_keys_published() {
  [[ "$issuer" == https://*.amazonaws.com ]] &&
    [[ "$(curl -sf -m 10 "$issuer/openid/v1/jwks")" == "$(kubectl get --raw /openid/v1/jwks)" ]]
}
expect_ok "API server signing keys are published at the issuer (${issuer})" signing_keys_published

# AssumeRoleWithWebIdentity is an unsigned call: only the token proves who asks.
assume_ingest_role() { # assume_ingest_role <namespace> <service account>
  local token role
  token="$(kubectl -n "$1" create token "$2" --audience sts.amazonaws.com --duration 10m)" || return 1
  role="$(kubectl -n flux-system get configmap cluster-settings -o jsonpath='{.data.ingest_role_arn}')"
  /snap/bin/aws sts assume-role-with-web-identity --role-arn "$role" \
    --role-session-name asoc-verify --web-identity-token "$token" --duration-seconds 900 >/dev/null 2>&1
}
if kubectl -n soc-ingest get serviceaccount vector >/dev/null 2>&1; then
  expect_ok "soc-ingest/vector can assume the ingest role" assume_ingest_role soc-ingest vector
else
  result 1 "soc-ingest/vector service account exists (asoc-cluster)"
fi
! assume_ingest_role soc-agents default
result $? "soc-agents/default cannot assume the ingest role"

echo "== Node"
node_reaches_metadata() {
  curl -sf -o /dev/null -m 4 -X PUT -H "X-aws-ec2-metadata-token-ttl-seconds: 60" \
    http://169.254.169.254/latest/api/token
}
expect_ok "the node itself still reaches the metadata service (control)" node_reaches_metadata

echo
if [[ "$failed" == 0 ]]; then echo "All checks passed."; else echo "Some checks failed."; fi
exit "$failed"
