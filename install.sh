#!/usr/bin/env bash
# Workshop installer. Phase 1 creates the kind cluster, labels the workers,
# and installs simulated GPUs. Later phases are not started by this script yet.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=versions.env
source "$ROOT/versions.env"

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
export KIND_EXPERIMENTAL_PROVIDER=docker

STATE_DIR="${HOME}/.runai-local/workshop"
LOG_DIR="${STATE_DIR}/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="${LOG_DIR}/phase1-$(date '+%Y%m%d-%H%M%S').log"

log() { printf '%s\n' "$*" | tee -a "$LOG_FILE"; }
fail() { log "ERROR: $*"; exit 1; }

need() {
  command -v "$1" >/dev/null 2>&1 || fail "$1 is not installed"
}

ram_gib() {
  local bytes
  bytes="$(sysctl -n hw.memsize)"
  echo $(( bytes / 1024 / 1024 / 1024 ))
}

profile_for_ram() {
  local ram="$1"
  if (( ram < MIN_RAM_GIB )); then
    fail "this Mac has ${ram} GiB RAM; the workshop lab stops below ${MIN_RAM_GIB} GiB"
  elif (( ram < FULL_RAM_GIB )); then
    echo "light"
  else
    echo "full"
  fi
}

kubectl_lab() { kubectl --context "$KUBE_CONTEXT" "$@"; }
helm_lab() { helm --kube-context "$KUBE_CONTEXT" "$@"; }

port_free() {
  local port="$1"
  if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
    return 1
  fi
  return 0
}

node_ready_count() {
  kubectl_lab get nodes --no-headers 2>/dev/null | awk '$2=="Ready"{c++} END{print c+0}'
}

gpu_on_pool() {
  local pool="$1"
  kubectl_lab get nodes -l "${GPU_POOL_LABEL}=${pool}" \
    -o jsonpath='{range .items[*]}{.status.allocatable.nvidia\.com/gpu}{"\n"}{end}'
}

wait_until() {
  local timeout="$1" label="$2"
  shift 2
  local start now
  start="$(date +%s)"
  while true; do
    if "$@"; then
      return 0
    fi
    now="$(date +%s)"
    if (( now - start >= timeout )); then
      fail "timed out after ${timeout}s waiting for ${label}"
    fi
    sleep 5
  done
}

nodes_ready() {
  [[ "$(kubectl_lab get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')" == "3" ]] \
    && [[ "$(node_ready_count)" == "3" ]]
}

gpus_ready() {
  local training inference
  training="$(gpu_on_pool "$TRAINING_POOL" | tr -d '[:space:]')"
  inference="$(gpu_on_pool "$INFERENCE_POOL" | tr -d '[:space:]')"
  [[ "$training" == "$GPU_COUNT" && "$inference" == "$GPU_COUNT" ]]
}

report_memory() {
  log ""
  log "Memory"
  docker info --format 'Docker VM: cpus={{.NCPU}} memory={{.MemTotal}}' | tee -a "$LOG_FILE"
  log "macOS memory pressure:"
  memory_pressure | tee -a "$LOG_FILE" || true
  log "Node capacity and allocatable:"
  kubectl_lab get nodes -o custom-columns='NAME:.metadata.name,CPU:.status.capacity.cpu,MEM:.status.capacity.memory,ALLOC_CPU:.status.allocatable.cpu,ALLOC_MEM:.status.allocatable.memory,GPU:.status.allocatable.nvidia\.com/gpu' | tee -a "$LOG_FILE"
  log "Requested resources:"
  local node
  for node in $(kubectl_lab get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}'); do
    log "-- ${node}"
    kubectl_lab describe node "$node" | awk '/Allocated resources:/,/Events:/' | tee -a "$LOG_FILE"
  done
}

phase1() {
  need docker
  need kind
  need kubectl
  need helm
  need lsof

  local ram profile
  ram="$(ram_gib)"
  profile="$(profile_for_ram "$ram")"
  log "Phase 1 cluster. RAM ${ram} GiB, profile ${profile}."
  log "kind $(kind version), kubectl client, helm $(helm version --short)"

  docker info >/dev/null 2>&1 || fail "Docker is not running"

  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
    log "cluster ${CLUSTER_NAME} already exists; reusing it"
  else
    port_free 80 || fail "host port 80 is already in use"
    port_free 443 || fail "host port 443 is already in use"
    log "creating cluster ${CLUSTER_NAME}"
    kind create cluster \
      --name "$CLUSTER_NAME" \
      --config "$ROOT/workshop/kind.yaml" \
      --image "$KIND_NODE_IMAGE" \
      --wait 5m >>"$LOG_FILE" 2>&1 || fail "kind could not create cluster ${CLUSTER_NAME}"
  fi

  kind export kubeconfig --name "$CLUSTER_NAME" >>"$LOG_FILE" 2>&1 \
    || fail "could not export kubeconfig for ${CLUSTER_NAME}"

  wait_until 180 "three Ready nodes" nodes_ready

  # kind names the workers <cluster>-worker and <cluster>-worker2.
  kubectl_lab label node "${CLUSTER_NAME}-worker" "${GPU_POOL_LABEL}=${TRAINING_POOL}" --overwrite >>"$LOG_FILE" 2>&1 \
    || fail "could not label ${CLUSTER_NAME}-worker"
  kubectl_lab label node "${CLUSTER_NAME}-worker2" "${GPU_POOL_LABEL}=${INFERENCE_POOL}" --overwrite >>"$LOG_FILE" 2>&1 \
    || fail "could not label ${CLUSTER_NAME}-worker2"
  kubectl_lab label node "${CLUSTER_NAME}-control-plane" "${GPU_POOL_LABEL}-" >>"$LOG_FILE" 2>&1 || true

  if [[ "$(kubectl_lab get nodes -l "${GPU_POOL_LABEL}=${TRAINING_POOL}" --no-headers | wc -l | tr -d ' ')" != "1" ]]; then
    fail "expected exactly one node labeled ${GPU_POOL_LABEL}=${TRAINING_POOL}"
  fi
  if [[ "$(kubectl_lab get nodes -l "${GPU_POOL_LABEL}=${INFERENCE_POOL}" --no-headers | wc -l | tr -d ' ')" != "1" ]]; then
    fail "expected exactly one node labeled ${GPU_POOL_LABEL}=${INFERENCE_POOL}"
  fi

  log "installing fake-gpu-operator ${FAKE_GPU_OPERATOR_VERSION}"
  helm_lab upgrade --install gpu-operator "$FAKE_GPU_OPERATOR_CHART" \
    --namespace gpu-operator --create-namespace \
    --version "$FAKE_GPU_OPERATOR_VERSION" \
    --values "$ROOT/workshop/fake-gpu-values.yaml" \
    --wait --timeout 10m >>"$LOG_FILE" 2>&1 \
    || fail "fake-gpu-operator install failed"

  wait_until 300 "4 simulated GPUs on each worker" gpus_ready

  log "Phase 1 gate passed."
  kubectl_lab get nodes -L "$GPU_POOL_LABEL" | tee -a "$LOG_FILE"
  kubectl_lab get nodes -o custom-columns='NAME:.metadata.name,POOL:.metadata.labels.run\.ai/simulated-gpu-node-pool,GPU:.status.allocatable.nvidia\.com/gpu,READY:.status.conditions[?(@.type=="Ready")].status' | tee -a "$LOG_FILE"
  report_memory
  log "Stopped after Phase 1. Later phases were not started."
}

phase1
