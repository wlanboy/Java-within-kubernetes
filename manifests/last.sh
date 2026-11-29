#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${NAMESPACE:-demo}"
SERVICE="${SERVICE:-hello-world}"
DEPLOYMENT="${DEPLOYMENT:-hello-world}"
LOCAL_PORT="${LOCAL_PORT:-8080}"
MGMT_LOCAL_PORT="${MGMT_LOCAL_PORT:-8081}"
MGMT_PORT="${MGMT_PORT:-8081}"
REQUESTS="${REQUESTS:-2000}"
CONCURRENCY="${CONCURRENCY:-50}"
IDEMPOTENCY_KEY="${IDEMPOTENCY_KEY:-load-test}"

HOST="http://localhost:${LOCAL_PORT}"
MGMT_HOST="http://localhost:${MGMT_LOCAL_PORT}"

FORWARD_PIDS=()
cleanup() {
  for pid in "${FORWARD_PIDS[@]}"; do
    kill "${pid}" 2>/dev/null || true
  done
}
trap cleanup EXIT

# Port-Forward nur aufbauen, wenn unter der lokalen URL noch nichts erreichbar ist
# (z.B. weil bereits manuell ein eigener Forward laeuft)
ensure_forward() {
  local url="$1" target="$2" ports="$3"
  if curl -s -o /dev/null "${url}"; then
    return
  fi
  echo "=== Starte Port-Forward zu ${target} (Namespace ${NAMESPACE}), Ports ${ports} ==="
  kubectl port-forward -n "${NAMESPACE}" "${target}" "${ports}" >/dev/null 2>&1 &
  FORWARD_PIDS+=($!)
  for _ in $(seq 1 20); do
    curl -s -o /dev/null "${url}" && return
    sleep 0.5
  done
  echo "WARNUNG: ${url} nach 10 s nicht erreichbar" >&2
}

# App-Port ueber den Service (80 -> 8080)
ensure_forward "${HOST}/hello" "svc/${SERVICE}" "${LOCAL_PORT}:80"
# Actuator-Port: im Service nicht freigegeben, daher direkt auf einen Pod des Deployments
ensure_forward "${MGMT_HOST}/actuator/health" "deploy/${DEPLOYMENT}" "${MGMT_LOCAL_PORT}:${MGMT_PORT}"

run_hey() {
  local label="$1" url="$2"
  echo
  echo "=== ${label}: ${url} ==="
  hey -n "${REQUESTS}" -c "${CONCURRENCY}" "${url}"
}

run_hey "Dienst"              "${HOST}/hello"
run_hey "Dienst (Idempotenz)" "${HOST}/cpu?key=${IDEMPOTENCY_KEY}"
run_hey "Actuator Health"     "${MGMT_HOST}/actuator/health"
run_hey "Prometheus Metrics"  "${MGMT_HOST}/actuator/prometheus"
