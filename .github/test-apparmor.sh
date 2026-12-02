#!/usr/bin/env bash
# Integration test for the AppArmor profile installers.
#
# Verifies the full chain: DaemonSet loads profiles into the kernel, test pods
# run under the correct profile, and unprivileged user/mount/pid namespace
# creation succeeds (the operation that fails on Ubuntu 24.04+ with
# kernel.apparmor_restrict_unprivileged_userns=1 when the profile is unconfined).
#
# Requirements:
#   - Linux with AppArmor kernel module
#   - Root (for k3s install, sysctl, reading apparmor profiles)
#   - Helm 3
#
# Usage:
#   sudo .github/test-apparmor.sh            # from repo root
#   sudo .github/test-apparmor.sh --cleanup  # also uninstall k3s when done

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CHART_DIR="$REPO_DIR/charts/retool"
NAMESPACE="apparmor-test"
RELEASE="apparmor-test"
CLEANUP_K3S=false

for arg in "$@"; do
  case "$arg" in
    --cleanup) CLEANUP_K3S=true ;;
  esac
done

passed=0
failed=0

pass() { echo "  PASS: $1"; passed=$((passed + 1)); }
fail() { echo "  FAIL: $1"; failed=$((failed + 1)); }

# ---------------------------------------------------------------------------
# Prerequisites
# ---------------------------------------------------------------------------
echo "=== Prerequisites ==="

if [[ "$(uname)" != "Linux" ]]; then
  echo "ERROR: This test must run on Linux (found $(uname))."
  exit 1
fi

if [[ ! -d /sys/kernel/security/apparmor ]]; then
  echo "ERROR: AppArmor kernel module is not loaded."
  exit 1
fi

if ! command -v helm &>/dev/null; then
  echo "ERROR: helm is not installed."
  exit 1
fi

echo "  Linux with AppArmor support detected."

# ---------------------------------------------------------------------------
# k3s setup
# ---------------------------------------------------------------------------
echo "=== k3s setup ==="

export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

if kubectl get nodes &>/dev/null; then
  echo "  k3s is already running, skipping install."
else
  echo "  Installing k3s..."
  curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="--disable=traefik" sh -
  echo "  Waiting for k3s to be ready..."
  for i in $(seq 1 60); do
    if kubectl get nodes --no-headers 2>/dev/null | grep -q .; then break; fi
    sleep 2
  done
  kubectl wait --for=condition=Ready node --all --timeout=120s
  echo "  k3s is ready."
fi

# ---------------------------------------------------------------------------
# sysctl — reproduce the Ubuntu 24.04+ restriction
# ---------------------------------------------------------------------------
echo "=== Enabling kernel.apparmor_restrict_unprivileged_userns ==="

sysctl -w kernel.apparmor_restrict_unprivileged_userns=1 || {
  echo "  WARNING: sysctl not available (older kernel?), test may not be meaningful."
}

# Left at the host's default, so each runner tests its own: 0 on Ubuntu 24.04,
# 1 on 26.04. At 1 runc's switch to a container's profile is stacked onto
# unconfined, which the profiles must handle (see apparmor_nsjail_configmap.yaml).
echo "  Kernel $(uname -r); kernel.apparmor_restrict_unprivileged_unconfined=$(sysctl -n kernel.apparmor_restrict_unprivileged_unconfined 2>/dev/null || echo unset)"
TEST_START=$(date '+%Y-%m-%d %H:%M:%S')

# ---------------------------------------------------------------------------
# ip6table_filter — the code executor's IPv6 iptables rules need it
# ---------------------------------------------------------------------------
# The code executor (4.98.0-edge and later) applies an ip6tables rule at
# startup and exits when the filter table is missing. The runner kernel
# doesn't have the module loaded, and the container can't load it.
echo "=== Loading ip6table_filter ==="

modprobe ip6table_filter || {
  echo "  WARNING: could not load ip6table_filter; the code executor's IPv6 rules will fail."
}

# ---------------------------------------------------------------------------
# Deploy AppArmor DaemonSets + ConfigMaps via helm template + kubectl apply
# ---------------------------------------------------------------------------
echo "=== Deploying AppArmor profiles ==="

kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

helm repo add bitnami https://charts.bitnami.com/bitnami --force-update 2>/dev/null || true
helm dependency build "$CHART_DIR" 2>/dev/null || true

# Render only the AppArmor-related manifests (DaemonSets + ConfigMaps).
# We use helm template with --show-only to select specific templates, avoiding
# the need for license keys, Postgres, or Retool images.
COMMON_SETS=(
  --set image.tag=latest
  --set config.encryptionKey=test
  --set config.jwtSecret=test
  --set config.postgresql.host=localhost
  --set config.postgresql.db=retool
  --set config.postgresql.port=5432
  --set workflows.enabled=true
  --set codeExecutor.appArmorProfileInstaller=true
  --set codeExecutor.useSeccompProfile=true
  --set rr.enabled=true
  --set rr.agentSandbox.enabled=true
  --set rr.agentSandbox.appArmorProfileInstaller=true
  --set rr.agentSandbox.jwtPublicKey=test
  --set rr.agentSandbox.jwtPrivateKey=test
  --set rr.agentSandbox.encryptionKey=0000000000000000000000000000000000000000000000000000000000000000
  --set rr.agentSandbox.hostNetwork=false
  --set rr.agentSandbox.initImage.digest=
  --set rr.gitServer.skipBlobStorageValidation=true
  --set nodeSelector=null
)

NSJAIL_TEMPLATES=(
  -s templates/apparmor_nsjail_configmap.yaml
  -s templates/apparmor_nsjail_daemonset.yaml
)

SANDBOX_TEMPLATES=(
  -s templates/apparmor_agent_sandbox_configmap.yaml
  -s templates/agent_sandbox_seccomp.yaml
)

echo "  Rendering and applying nsjail AppArmor manifests..."
helm template "$RELEASE" "$CHART_DIR" "${COMMON_SETS[@]}" "${NSJAIL_TEMPLATES[@]}" \
  | kubectl apply -n "$NAMESPACE" -f -

echo "  Rendering and applying agent-sandbox AppArmor manifests..."
helm template "$RELEASE" "$CHART_DIR" "${COMMON_SETS[@]}" "${SANDBOX_TEMPLATES[@]}" \
  | kubectl apply -n "$NAMESPACE" -f -

# ---------------------------------------------------------------------------
# Wait for DaemonSets
# ---------------------------------------------------------------------------
echo "=== Waiting for DaemonSets ==="

for ds in $(kubectl get daemonsets -n "$NAMESPACE" -o name); do
  kubectl rollout status "$ds" -n "$NAMESPACE" --timeout=120s
  echo "  $ds ready."
done

# ---------------------------------------------------------------------------
# Verify profiles are loaded in the kernel
# ---------------------------------------------------------------------------
echo "=== Checking loaded AppArmor profiles ==="

PROFILES=$(cat /sys/kernel/security/apparmor/profiles)

if echo "$PROFILES" | grep -q "retool-executor (enforce)"; then
  pass "retool-executor profile loaded"
else
  fail "retool-executor profile NOT found in kernel"
fi

if echo "$PROFILES" | grep -q "retool-executor-restricted (enforce)"; then
  pass "retool-executor-restricted profile loaded"
else
  fail "retool-executor-restricted profile NOT found in kernel"
fi

if echo "$PROFILES" | grep -q "retool-agent-sandbox (enforce)"; then
  pass "retool-agent-sandbox profile loaded"
else
  fail "retool-agent-sandbox profile NOT found in kernel"
fi

# ---------------------------------------------------------------------------
# Executors: the real images run nsjail under the chart's securityContext
# ---------------------------------------------------------------------------
echo "=== Testing the executors run nsjail ==="

if "$SCRIPT_DIR/test-executor-nsjail.sh" "$NAMESPACE"; then
  pass "code-executor and js-executor run nsjail, with every other process restricted"
else
  fail "code-executor or js-executor failed under the AppArmor profiles (details above)"
fi

# ---------------------------------------------------------------------------
# Test pod: retool-agent-sandbox profile
# ---------------------------------------------------------------------------
echo "=== Testing retool-agent-sandbox profile ==="

# Runs like a sandbox job pod: non-root, no privilege escalation, no
# capabilities. The real sandbox's start.sh execs /retool/agent_executor/oci,
# which creates every namespace. The pod puts a script at that path, so the
# retool-agent-sandbox attachment applies to it the same way. A shell
# runs it, like start.sh: runc's own exec into the container never attaches.
kubectl apply -n "$NAMESPACE" -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: test-sandbox
spec:
  restartPolicy: Never
  securityContext:
    runAsUser: 1001
    runAsGroup: 1001
    fsGroup: 1001
  containers:
    - name: test-sandbox
      image: busybox:1.37
      command: ["sleep", "300"]
      securityContext:
        allowPrivilegeEscalation: false
        capabilities:
          drop: ["ALL"]
        appArmorProfile:
          type: Localhost
          localhostProfile: retool-agent-sandbox
      volumeMounts:
        - name: agent-executor
          mountPath: /retool/agent_executor
  volumes:
    - name: agent-executor
      emptyDir: {}
EOF

kubectl wait --for=condition=Ready pod/test-sandbox -n "$NAMESPACE" --timeout=60s

# What the sandbox does: a user and network namespace like spawnRunsc, then a
# child stopped by a signal and a child's environ read, which need the profile's
# signal and ptrace rules to match its own stacked label.
kubectl exec -i test-sandbox -n "$NAMESPACE" -- sh -c 'cat > /retool/agent_executor/oci && chmod +x /retool/agent_executor/oci' <<'EOF'
#!/bin/sh
echo "label=$(cat /proc/self/attr/current)"
unshare -U -r -n -m -p -f true && echo userns=ok
sleep 30 & c=$!; kill -TERM $c && echo kill=ok; wait $c
sleep 30 & c=$!; cat /proc/$c/environ >/dev/null && echo read=ok; kill $c
EOF

CURRENT=$(kubectl exec test-sandbox -n "$NAMESPACE" -- cat /proc/self/attr/current 2>/dev/null || echo "UNKNOWN")
if [[ "$CURRENT" == "retool-agent-sandbox "* || "$CURRENT" == "retool-agent-sandbox//&"* ]]; then
  pass "test-sandbox pod running under retool-agent-sandbox profile ($CURRENT)"
else
  fail "test-sandbox pod profile is '$CURRENT', expected retool-agent-sandbox"
fi

OUT=$(kubectl exec test-sandbox -n "$NAMESPACE" -- sh -c /retool/agent_executor/oci 2>&1 || true)
echo "$OUT" | sed 's/^/    /'
if [[ "$OUT" == *"label=retool-agent-sandbox"* && "$OUT" != *"label="*"unconfined"* ]]; then
  pass "/retool/agent_executor/oci runs under retool-agent-sandbox without an unconfined layer"
else
  fail "/retool/agent_executor/oci should run under retool-agent-sandbox without an unconfined layer"
fi
for check in userns kill read; do
  if [[ "$OUT" == *"$check=ok"* ]]; then
    pass "$check check succeeds in /retool/agent_executor/oci"
  else
    fail "$check check FAILED in /retool/agent_executor/oci"
  fi
done

# The shell kubectl exec starts runs as retool-agent-sandbox//&unconfined on
# hosts that stack (Ubuntu 26.04), and as retool-agent-sandbox elsewhere. Its own
# children must still take signals, and only oci may create user namespaces
# where the host stacks.
OUT=$(kubectl exec test-sandbox -n "$NAMESPACE" -- sh -c 'sleep 30 & c=$!; kill -TERM $c && echo kill=ok' 2>&1 || true)
if [[ "$OUT" == *"kill=ok"* ]]; then
  pass "a shell under $CURRENT can signal its own child"
else
  fail "a shell under $CURRENT could not signal its own child: $OUT"
fi
if [[ "$CURRENT" == *"//&unconfined"* ]]; then
  if kubectl exec test-sandbox -n "$NAMESPACE" -- unshare -U -r -n true 2>/dev/null; then
    fail "unshare outside /retool/agent_executor/oci created a user namespace under $CURRENT"
  else
    pass "unshare outside /retool/agent_executor/oci is still denied under $CURRENT"
  fi
else
  if kubectl exec test-sandbox -n "$NAMESPACE" -- unshare -U -r -n -m -p -f true 2>/dev/null; then
    pass "unshare -U -r -n -m -p -f succeeds under retool-agent-sandbox"
  else
    fail "unshare -U -r -n -m -p -f FAILED under retool-agent-sandbox"
  fi
fi

# ---------------------------------------------------------------------------
# Real agent-sandbox image
# ---------------------------------------------------------------------------
# Runs the real image with the chart's sandbox job pod spec. The retool-agent-sandbox
# attachment only works while the image's start.sh execs /retool/agent_executor/oci,
# so every process the image starts must run as plain retool-agent-sandbox. On
# hosts that stack (Ubuntu 26.04) they would carry //&unconfined otherwise.
# Uses the newest X.Y.Z-edge tag, or $AGENT_SANDBOX_IMAGE_TAG.
if [[ -z "${AGENT_SANDBOX_IMAGE_TAG:-}" ]]; then
  AGENT_SANDBOX_IMAGE_TAG=$(curl -fsS "https://hub.docker.com/v2/repositories/tryretool/agent-sandbox-service/tags?page_size=100&ordering=last_updated" \
    | jq -r '[.results[].name | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+-edge$"))][0] // empty')
fi
echo "=== Running the real agent-sandbox image at ${AGENT_SANDBOX_IMAGE_TAG:-<none>} ==="

if [[ -z "$AGENT_SANDBOX_IMAGE_TAG" ]]; then
  fail "no X.Y.Z-edge tag found for tryretool/agent-sandbox-service; set AGENT_SANDBOX_IMAGE_TAG"
else
  # The job template is JSON inside a ConfigMap. The TUN device plugin and the
  # resource requests are dropped so the pod schedules on a bare test node.
  helm template "$RELEASE" "$CHART_DIR" "${COMMON_SETS[@]}" \
    --set rr.agentSandbox.sandboxNetwork.devicePlugin=false \
    -s templates/deployment_agent_sandbox.yaml \
    | awk '/job-template.json: \|/ { p = 1; next } p && /^(---|[^ ])/ { exit } p { sub(/^    /, ""); print }' \
    | sed "s/__IMAGE_TAG__/$AGENT_SANDBOX_IMAGE_TAG/g" \
    | jq '{apiVersion: "v1", kind: "Pod", metadata: {name: "real-sandbox"}, spec: .spec.template.spec}
          | del(.spec.containers[0].resources)' \
    | kubectl apply -n "$NAMESPACE" -f -

  if kubectl wait --for=condition=Ready pod/real-sandbox -n "$NAMESPACE" --timeout=300s; then
    # pid|comm|label|cmdline for every process but the listing shell itself.
    PROCS=$(kubectl exec real-sandbox -n "$NAMESPACE" -c agent-sandbox -- sh -c '
      for d in /proc/[0-9]*; do
        p=${d#/proc/}; [ "$p" = $$ ] && continue
        printf "%s|%s|%s|%s\n" "$p" "$(cat $d/comm 2>/dev/null)" "$(cat $d/attr/current 2>/dev/null)" \
          "$(tr "\0" " " < $d/cmdline 2>/dev/null | cut -c1-100)"
      done' 2>&1 || true)
    echo "$PROCS" | sed 's/^/    /'
    if echo "$PROCS" | awk -F'|' '$1 == 1 && $4 ~ /(^| )\/retool\/agent_executor\/oci( |$)/ { found = 1 } END { exit !found }'; then
      pass "the image's PID 1 is /retool/agent_executor/oci"
    else
      fail "the image's PID 1 is not /retool/agent_executor/oci, so the retool-agent-sandbox attachment never applies"
    fi
    if echo "$PROCS" | awk -F'|' 'NF == 4 { n++; if ($3 != "retool-agent-sandbox (enforce)") bad = 1 } END { exit !(n > 0 && !bad) }'; then
      pass "every process in the real image runs as plain retool-agent-sandbox"
    else
      fail "a process in the real image is not plain retool-agent-sandbox (see above)"
    fi
  else
    kubectl describe pod real-sandbox -n "$NAMESPACE" | tail -20 | sed 's/^/    /'
    kubectl logs real-sandbox -n "$NAMESPACE" -c agent-sandbox --tail=20 2>&1 | sed 's/^/    /' || true
    fail "the real agent-sandbox image did not become Ready"
  fi
fi

# ---------------------------------------------------------------------------
# COS mode: verify profiles render without userns keyword
# ---------------------------------------------------------------------------
echo "=== COS mode: verifying profiles omit userns ==="

COS_NSJAIL_PROFILE=$(helm template "$RELEASE" "$CHART_DIR" "${COMMON_SETS[@]}" \
  --set codeExecutor.appArmorProfileInstaller=cos \
  "${NSJAIL_TEMPLATES[@]}")

if echo "$COS_NSJAIL_PROFILE" | grep -qE "^\s+userns,"; then
  fail "COS nsjail profile should NOT contain 'userns' rule"
else
  pass "COS nsjail profile correctly omits 'userns'"
fi

COS_SANDBOX_PROFILE=$(helm template "$RELEASE" "$CHART_DIR" "${COMMON_SETS[@]}" \
  --set rr.agentSandbox.appArmorProfileInstaller=cos \
  "${SANDBOX_TEMPLATES[@]}")

if echo "$COS_SANDBOX_PROFILE" | grep -qE "^\s+userns,"; then
  fail "COS agent-sandbox profile should NOT contain 'userns' rule"
else
  pass "COS agent-sandbox profile correctly omits 'userns'"
fi

# Also verify case-insensitive handling (COS, Cos)
COS_UPPER_PROFILE=$(helm template "$RELEASE" "$CHART_DIR" "${COMMON_SETS[@]}" \
  --set codeExecutor.appArmorProfileInstaller=COS \
  "${NSJAIL_TEMPLATES[@]}")

if echo "$COS_UPPER_PROFILE" | grep -qE "^\s+userns,"; then
  fail "Uppercase 'COS' should also omit 'userns' rule"
else
  pass "Uppercase 'COS' correctly omits 'userns'"
fi

# ---------------------------------------------------------------------------
# Cleanup
# ---------------------------------------------------------------------------
echo "=== Cleanup ==="

kubectl delete pod test-sandbox real-sandbox -n "$NAMESPACE" --grace-period=0 --force 2>/dev/null || true
kubectl delete namespace "$NAMESPACE" --wait=false 2>/dev/null || true

if $CLEANUP_K3S; then
  echo "  Uninstalling k3s..."
  /usr/local/bin/k3s-uninstall.sh 2>/dev/null || true
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo ""
echo "=== Results: $passed passed, $failed failed ==="

if [[ $failed -gt 0 ]]; then
  echo ""
  echo "=== AppArmor kernel lines since $TEST_START ==="
  journalctl -k --since "$TEST_START" --no-pager 2>/dev/null \
    | grep -E 'apparmor="(DENIED|AUDIT)"' | grep -v 'cri-containerd.apparmor.d' | tail -40 || true
  exit 1
fi
