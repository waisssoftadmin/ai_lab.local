#!/usr/bin/env bash
#
# install-runai-full.sh
#
# Installs the open-source NVIDIA Run:ai platform (control plane + cluster),
# agentgateway, kagent and Agent Substrate on this Mac, inside one local
# kind cluster, and prints the login details and the gateway demo keys.
#
# Usage:
#   ./install-runai-full.sh install       install or repair, safe to re-run
#   ./install-runai-full.sh check         prerequisite lines for the Mac app
#   ./install-runai-full.sh status        one status screen
#   ./install-runai-full.sh credentials   URL, username and password
#   ./install-runai-full.sh demo-gateway  run the agentgateway demonstration
#   ./install-runai-full.sh delete        remove Run:ai, agentgateway, kagent, Agent Substrate, Docker, kind, kubectl and helm
#
# Every step prints its number, what it is doing, and a live status line.
# Full output goes to the log file. Progress for the Mac app is written when
# RUNAI_PROGRESS_FILE is set.

set -uo pipefail

CLUSTER="runai-full"
CONTEXT="kind-${CLUSTER}"
DOMAIN="runai.localhost"
GATEWAY_DOMAIN="gateway.runai.localhost"
GATEWAY_URL="https://${GATEWAY_DOMAIN}/v1/chat/completions"
TEAM_A_KEY="demo-team-a"
TEAM_B_KEY="demo-team-b"
AGW_VERSION="v1.8.1"
GWAPI_VERSION="1.7.0"
KAGENT_VERSION="1.1.0"
KAGENT_URL="https://kagent.runai.localhost"
AGENTGATEWAY_UI_URL="https://agentgateway.runai.localhost/ui/"
PROMETHEUS_URL="https://prometheus.runai.localhost/graph"
URL="https://${DOMAIN}"
CHART_VERSION="3.0.30"
KIND_NODE_IMAGE="kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
ADMIN_EMAIL="admin@runai.localhost"
ADMIN_PASSWORD="RunaiLocal1!"
GPU_PRODUCT="NVIDIA-A10"
GPU_COUNT=4
GPU_MEMORY_MIB=24564
MIN_CPUS=8
MIN_MEM_GIB=12
MIN_MAC_MEM_GIB=16
MIN_DISK_GIB=30
INGRESS_MANIFEST="https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.3/deploy/static/provider/kind/deploy.yaml"
HELM_REPO="https://helm.ngc.nvidia.com/nvidia/runai-oss"

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

STATE_DIR="${HOME}/.runai-local/full"
LOG_DIR="${HOME}/.runai-local/logs"
KUBECONFIG_FILE="${STATE_DIR}/kubeconfig"
CERT_DIR="${STATE_DIR}/certs"
CREDS_FILE="${STATE_DIR}/credentials"
mkdir -p "$STATE_DIR" "$LOG_DIR"
export KUBECONFIG="$KUBECONFIG_FILE"

TOTAL_STEPS=18
STEP=0
STEP_NAME=""
STEP_T0=0
LOG_FILE=""
SPIN_PID=""

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_RESET=$'\033[0m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'
  C_GREEN=$'\033[32m'; C_RED=$'\033[31m'; C_YELLOW=$'\033[33m'; C_CYAN=$'\033[36m'; C_BLUE=$'\033[34m'
else
  C_RESET=""; C_DIM=""; C_BOLD=""; C_GREEN=""; C_RED=""; C_YELLOW=""; C_CYAN=""; C_BLUE=""
fi
INTERACTIVE=0; [[ -t 1 ]] && INTERACTIVE=1

ts() { date '+%H:%M:%S'; }
fmt_dur() { local s=$1; if (( s >= 60 )); then printf '%dm%02ds' $((s / 60)) $((s % 60)); else printf '%ds' "$s"; fi; }
log() { [[ -n "$LOG_FILE" ]] && printf '[%s] %s\n' "$(ts)" "$*" >>"$LOG_FILE"; return 0; }

progress_write() {
  local state="$1" detail="${2:-}"
  [[ -n "${RUNAI_PROGRESS_FILE:-}" ]] || return 0
  local pct=0
  (( TOTAL_STEPS > 0 )) && pct=$(( STEP * 100 / TOTAL_STEPS ))
  [[ "$state" == "success" ]] && pct=100
  local tmp="${RUNAI_PROGRESS_FILE}.tmp"
  {
    printf 'STATE=%s\n' "$state"
    printf 'STEP=%s\n' "$STEP"
    printf 'TOTAL=%s\n' "$TOTAL_STEPS"
    printf 'TITLE=%s\n' "$STEP_NAME"
    printf 'DETAIL=%s\n' "$detail"
    printf 'PERCENT=%s\n' "$pct"
  } >"$tmp"
  mv "$tmp" "$RUNAI_PROGRESS_FILE"
}

clear_line() { (( INTERACTIVE )) && printf '\r\033[2K'; return 0; }
info() { clear_line; printf '%s  %s*%s %s\n' "$(ts)" "$C_CYAN" "$C_RESET" "$*"; log "INFO $*"; }
warn() { clear_line; printf '%s  %s!%s %s\n' "$(ts)" "$C_YELLOW" "$C_RESET" "$*"; log "WARN $*"; }
ok()   { clear_line; printf '%s  %s+%s %s\n' "$(ts)" "$C_GREEN" "$C_RESET" "$*"; log "OK   $*"; }

banner() {
  printf '\n%s%sai_lab.local%s  learning lab and demo  %s\n' "$C_BOLD" "$C_BLUE" "$C_RESET" "$CHART_VERSION"
  printf '%s  %s%s\n\n' "$C_DIM" "$*" "$C_RESET"
}

step_begin() {
  STEP=$((STEP + 1))
  STEP_NAME="$1"
  STEP_T0=$(date +%s)
  clear_line
  printf '\n%s  %s[%2d/%d]%s %s%s%s\n' "$(ts)" "$C_BOLD" "$STEP" "$TOTAL_STEPS" "$C_RESET" "$C_BOLD" "$STEP_NAME" "$C_RESET"
  log "STEP ${STEP}/${TOTAL_STEPS} ${STEP_NAME}"
  progress_write running "$STEP_NAME"
}

step_end() {
  local d=$(( $(date +%s) - STEP_T0 ))
  clear_line
  printf '%s  %s+ [%2d/%d] %s%s  %s(%s)%s\n' "$(ts)" "$C_GREEN" "$STEP" "$TOTAL_STEPS" "$STEP_NAME" "$C_RESET" "$C_DIM" "$(fmt_dur "$d")" "$C_RESET"
  log "DONE ${STEP}/${TOTAL_STEPS} ${STEP_NAME} in $(fmt_dur "$d")"
  progress_write running "$STEP_NAME"
}

spinner_stop() {
  if [[ -n "$SPIN_PID" ]]; then
    kill "$SPIN_PID" 2>/dev/null
    wait "$SPIN_PID" 2>/dev/null
    SPIN_PID=""
  fi
  clear_line
}

fail() {
  local msg="$1"; shift
  spinner_stop
  printf '\n%s  FAILED%s  step %d/%d: %s\n' "$C_RED$C_BOLD" "$C_RESET" "$STEP" "$TOTAL_STEPS" "$STEP_NAME"
  printf '     %s%s%s\n' "$C_RED" "$msg" "$C_RESET"
  log "FAIL step ${STEP}: ${msg}"
  progress_write fail "$msg"
  if [[ $# -gt 0 ]] && kubectl --context "$CONTEXT" get nodes >/dev/null 2>&1; then
    printf '\n  Diagnostics\n'
    local ns
    for ns in "$@"; do
      printf '  pods in %s\n' "$ns"
      kubectl --context "$CONTEXT" -n "$ns" get pods -o wide 2>&1 | sed 's/^/     /'
    done
  fi
  [[ -n "$LOG_FILE" ]] && printf '\n  Full log: %s\n' "$LOG_FILE"
  printf '  Fix the cause and run the installer again, or remove everything with:\n    %s delete\n\n' "$0"
  exit 1
}

k() { kubectl --context "$CONTEXT" "$@"; }

live_status() {
  local ns="$1"
  case "$ns" in
    docker) docker info --format 'docker {{.ServerVersion}} · {{.NCPU}} cpus' 2>/dev/null || echo "waiting for Docker" ;;
    kind) docker ps --filter "name=${CLUSTER}-control-plane" --format 'node: {{.Status}}' 2>/dev/null ;;
    gpu) k get nodes -o jsonpath='GPUs {.items[0].status.allocatable.nvidia\.com/gpu}' 2>/dev/null ;;
    ui) curl -sk -o /dev/null -w 'UI HTTP %{http_code}' --max-time 3 "$URL/" 2>/dev/null || echo "UI not reachable yet" ;;
    cluster)
      local token state
      token=$(cp_token 2>/dev/null || true)
      if [[ -n "$token" ]]; then
        state=$(curl -sk --max-time 8 -H "Authorization: Bearer $token" "$URL/api/v1/clusters" \
          | python3 -c 'import sys,json
try:
  cs=json.load(sys.stdin)
  print(next((c.get("status",{}).get("state") or "unknown" for c in cs if c.get("name")=="runai-full"), "not registered"))
except Exception:
  print("waiting")' 2>/dev/null)
        echo "cluster ${state:-waiting}"
      else
        echo "waiting for the control plane"
      fi
      ;;
    *)
      k -n "$ns" get pods --no-headers 2>/dev/null \
        | awk '{split($2,r,"/"); if (r[1]==r[2] && $3=="Running") ok++; tot++} END{printf "pods ready %d/%d", ok+0, tot+0}'
      ;;
  esac
}

run_live() {
  local ns="$1" desc="$2"; shift 2
  local t0; t0=$(date +%s)
  log "RUN $* (live status: $ns)"
  "$@" >>"$LOG_FILE" 2>&1 &
  local cmd_pid=$!
  if (( INTERACTIVE )); then
    (
      local frames='|/-\' i=0 st="" last=0 now
      while :; do
        now=$(date +%s)
        if (( now - last >= 3 )); then st=$(live_status "$ns"); last=$now; fi
        printf '\r\033[2K     %s%s%s %s  %s%s%s  %s%s%s' "$C_CYAN" "${frames:i++%4:1}" "$C_RESET" "$desc" \
          "$C_DIM" "$(fmt_dur $((now - t0)))" "$C_RESET" "$C_DIM" "$st" "$C_RESET"
        sleep 0.2
      done
    ) &
    SPIN_PID=$!
  else
    printf '     ... %s\n' "$desc"
  fi
  local rc=0
  wait "$cmd_pid" || rc=$?
  spinner_stop
  local d=$(( $(date +%s) - t0 ))
  if (( rc != 0 )); then
    printf '     x %s  (%s)\n' "$desc" "$(fmt_dur "$d")"
    log "RUN failed rc=$rc"
    return "$rc"
  fi
  printf '     + %s  %s(%s)%s\n' "$desc" "$C_DIM" "$(fmt_dur "$d")" "$C_RESET"
  return 0
}

wait_for() {
  local timeout="$1" desc="$2" ns="$3" check="$4"
  local t0; t0=$(date +%s)
  local st="" last=-10 now
  while :; do
    if "$check"; then
      clear_line
      printf '     + %s  %s(%s)%s\n' "$desc" "$C_DIM" "$(fmt_dur $(( $(date +%s) - t0 )))" "$C_RESET"
      log "WAIT ok: $desc"
      return 0
    fi
    now=$(date +%s)
    if (( now - t0 >= timeout )); then
      clear_line
      printf '     x %s  timed out after %s\n' "$desc" "$(fmt_dur "$timeout")"
      log "WAIT timeout: $desc"
      return 1
    fi
    if (( now - last >= 3 )); then st=$(live_status "$ns"); last=$now; progress_write running "$desc ${st}"; fi
    if (( INTERACTIVE )); then
      printf '\r\033[2K     ... %s  %s / %s  %s' "$desc" "$(fmt_dur $((now - t0)))" "$(fmt_dur "$timeout")" "$st"
    elif (( now - last >= 20 )); then
      printf '     ... %s (%s) %s\n' "$desc" "$(fmt_dur $((now - t0)))" "$st"; last=$now
    fi
    sleep 2
  done
}

trap 'spinner_stop' EXIT
trap 'spinner_stop; printf "\n  Interrupted. Run again to continue, or: %s delete\n" "$0"; exit 130' INT TERM

check_docker() { docker info >/dev/null 2>&1; }
check_nodes() { k get nodes --no-headers 2>/dev/null | awk 'NF{n++; if ($2=="Ready") r++} END{exit !(n>0 && n==r)}'; }
check_ingress() { k -n ingress-nginx get pods -l app.kubernetes.io/component=controller --no-headers 2>/dev/null | awk '$3=="Running"{ok=1} END{exit !ok}'; }
check_prom() {
  local total notready
  total=$(k -n monitoring get pods --no-headers 2>/dev/null | wc -l | tr -d ' ')
  notready=$(k -n monitoring get pods --no-headers 2>/dev/null | awk '{split($2,r,"/"); if ($3!="Running" && $3!="Completed") n++; else if ($3=="Running" && r[1]!=r[2]) n++} END{print n+0}')
  [[ "$total" -gt 0 && "$notready" == "0" ]]
}
check_fgo() {
  local total notready
  total=$(k -n gpu-operator get pods --no-headers 2>/dev/null | wc -l | tr -d ' ')
  notready=$(k -n gpu-operator get pods --no-headers 2>/dev/null | awk '{split($2,r,"/"); if ($3!="Running" && $3!="Completed") n++; else if ($3=="Running" && r[1]!=r[2]) n++} END{print n+0}')
  [[ "$total" -gt 0 && "$notready" == "0" ]]
}
check_gpus() { local g; g=$(k get nodes -o jsonpath='{.items[0].status.allocatable.nvidia\.com/gpu}' 2>/dev/null); [[ -n "$g" && "$g" -ge "$GPU_COUNT" ]]; }
check_ui() { local code; code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 "$URL/" 2>/dev/null || true); [[ "$code" == "200" ]]; }
check_version() { curl -sk --max-time 8 "$URL/_version" 2>/dev/null | grep -q "$CHART_VERSION"; }
check_runai_pods() {
  local total notready
  total=$(k -n runai get pods --no-headers 2>/dev/null | wc -l | tr -d ' ')
  notready=$(k -n runai get pods --no-headers 2>/dev/null | awk '{split($2,r,"/"); if ($3!="Running" && $3!="Completed") n++; else if ($3=="Running" && r[1]!=r[2]) n++} END{print n+0}')
  [[ "$total" -gt 0 && "$notready" == "0" ]]
}
check_connected() {
  local token state
  token=$(cp_token 2>/dev/null) || return 1
  state=$(curl -sk --max-time 10 -H "Authorization: Bearer $token" "$URL/api/v1/clusters" \
    | python3 -c 'import sys,json
cs=json.load(sys.stdin)
print(next((c.get("status",{}).get("state") or "" for c in cs if c.get("name")=="runai-full"), ""))' 2>/dev/null)
  [[ "$state" == "Connected" ]]
}

need_tools() {
  local missing=() t
  for t in docker kind kubectl helm curl python3 openssl jq; do command -v "$t" >/dev/null 2>&1 || missing+=("$t"); done
  if (( ${#missing[@]} )); then
    fail "missing tools: ${missing[*]}"
  fi
  docker_app_present || fail "Docker Desktop is not installed"
}

docker_app_present() {
  [[ -d /Applications/Docker.app || -d "${HOME}/Applications/Docker.app" ]]
}

brew_install() {
  local formula="$1"
  command -v brew >/dev/null 2>&1 || fail "Homebrew is required to install ${formula}"
  brew list --formula "$formula" >/dev/null 2>&1 && return 0
  brew install "$formula" >>"$LOG_FILE" 2>&1 || fail "could not install ${formula}"
}

install_docker_desktop() {
  docker_app_present && return 0
  local arch dmg mount
  arch="$(uname -m)"
  [[ "$arch" == "arm64" ]] || arch="amd64"
  dmg="${STATE_DIR}/Docker.dmg"
  mkdir -p "$STATE_DIR"
  info "downloading Docker Desktop"
  curl -fL --retry 3 -o "$dmg" "https://desktop.docker.com/mac/main/${arch}/Docker.dmg" >>"$LOG_FILE" 2>&1 \
    || fail "could not download Docker Desktop"
  mount="$(hdiutil attach -nobrowse -noverify "$dmg" | awk 'END{print $NF}')"
  [[ -d "${mount}/Docker.app" ]] || fail "Docker Desktop disk image did not contain Docker.app"
  ditto "${mount}/Docker.app" /Applications/Docker.app >>"$LOG_FILE" 2>&1 || fail "could not copy Docker Desktop to Applications"
  hdiutil detach "$mount" >>"$LOG_FILE" 2>&1 || true
  rm -f "$dmg"
  ok "Docker Desktop installed"
}

configure_docker_resources() {
  local settings="${HOME}/Library/Group Containers/group.com.docker/settings-store.json"
  if ! mkdir -p "$(dirname "$settings")" 2>/dev/null; then
    info "Docker settings are not writable yet; resource limits will be checked after Docker starts"
    return 0
  fi
  if ! python3 - "$settings" <<'PY'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
data = {}
if path.exists():
    try:
        data = json.loads(path.read_text())
    except Exception:
        data = {}
data["Cpus"] = max(int(data.get("Cpus") or 0), 10)
data["MemoryMiB"] = max(int(data.get("MemoryMiB") or 0), 15872)
data["LicenseTermsVersion"] = max(int(data.get("LicenseTermsVersion") or 0), 2)
data["DisplayedOnboarding"] = True
path.write_text(json.dumps(data))
PY
  then
    info "could not update Docker Desktop resource settings"
    return 0
  fi
}

ensure_homebrew() {
  if command -v brew >/dev/null 2>&1; then
    return 0
  fi
  info "Homebrew is missing; installing it"
  local helper_dir askpass installer
  helper_dir="$(mktemp -d "${TMPDIR:-/tmp}/runai-brew.XXXXXX")"
  askpass="${helper_dir}/askpass"
  installer="${helper_dir}/install.sh"
  cat >"$askpass" <<'EOF'
#!/bin/bash
osascript -e 'text returned of (display dialog "ai_lab.local needs the Mac password to install Homebrew." default answer "" with hidden answer buttons {"Cancel", "Install"} default button "Install" with title "ai_lab.local")'
EOF
  chmod 700 "$askpass"
  curl -fsSL --retry 3 https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh -o "$installer" >>"$LOG_FILE" 2>&1 \
    || { rm -rf "$helper_dir"; fail "could not download the Homebrew installer"; }
  info "Homebrew may ask for the Mac password, and it installs the Command Line Tools when they are missing"
  if ! SUDO_ASKPASS="$askpass" NONINTERACTIVE=1 /bin/bash "$installer" >>"$LOG_FILE" 2>&1; then
    rm -rf "$helper_dir"
    fail "Homebrew could not be installed"
  fi
  rm -rf "$helper_dir"
  if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [[ -x /usr/local/bin/brew ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
  fi
  hash -r
  command -v brew >/dev/null 2>&1 || fail "Homebrew was installed but brew is not available"
  ok "Homebrew installed at $(command -v brew)"
}

ensure_prerequisites() {
  ensure_homebrew
  local formula
  for formula in kind kubernetes-cli helm docker jq; do
    if ! brew list --formula "$formula" >/dev/null 2>&1; then
      info "installing ${formula}"
      brew_install "$formula"
    fi
  done
  hash -r
  local kind_ver
  kind_ver="$(kind version 2>/dev/null | awk '{print $2}' | sed 's/^v//')"
  if [[ -n "$kind_ver" ]] && [[ "$(printf '%s\n' "0.33.0" "$kind_ver" | sort -V | head -n 1)" != "0.33.0" ]]; then
    info "upgrading kind so the cluster can run Kubernetes 1.37"
    brew upgrade kind >>"$LOG_FILE" 2>&1 || fail "could not upgrade kind"
    hash -r
  fi
  install_docker_desktop
  configure_docker_resources
  ok "required tools are installed"
}

remove_protected() {
  local path
  local leftover=()
  for path in "$@"; do
    [[ -e "$path" || -L "$path" ]] || continue
    rm -f "$path" 2>/dev/null || true
    if [[ -e "$path" || -L "$path" ]]; then leftover+=("$path"); fi
  done
  (( ${#leftover[@]} == 0 )) && return 0
  info "macOS needs an administrator password to remove ${leftover[*]}"
  local quoted=""
  for path in "${leftover[@]}"; do quoted+=" $(printf '%q' "$path")"; done
  osascript -e "do shell script \"rm -f ${quoted}\" with administrator privileges" >>"$LOG_FILE" 2>&1 || return 1
  for path in "${leftover[@]}"; do
    [[ -e "$path" || -L "$path" ]] && return 1
  done
  return 0
}

remove_docker_and_tools() {
  info "stopping Docker Desktop"
  osascript -e 'quit app "Docker"' >>"$LOG_FILE" 2>&1 || true
  osascript -e 'quit app "Docker Desktop"' >>"$LOG_FILE" 2>&1 || true
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -f '/Applications/Docker.app' >/dev/null 2>&1 || break
    sleep 1
  done
  pkill -f '/Applications/Docker.app' >/dev/null 2>&1 || true
  rm -rf /Applications/Docker.app "${HOME}/Applications/Docker.app" \
    "${HOME}/Library/Group Containers/group.com.docker" \
    "${HOME}/Library/Application Support/Docker Desktop" \
    "${HOME}/.docker" >>"$LOG_FILE" 2>&1 || true
  if command -v brew >/dev/null 2>&1; then
    local formula
    for formula in docker kind kubernetes-cli helm; do
      brew list --formula "$formula" >/dev/null 2>&1 || continue
      brew uninstall --ignore-dependencies "$formula" >>"$LOG_FILE" 2>&1 || true
    done
  fi
  remove_protected /usr/local/bin/docker /usr/local/bin/kind /usr/local/bin/kubectl /usr/local/bin/helm \
    /opt/homebrew/bin/docker /opt/homebrew/bin/kind /opt/homebrew/bin/kubectl /opt/homebrew/bin/helm \
    || fail "could not remove kind, kubectl, helm or the Docker command"
  # Docker Desktop data lives in a protected macOS container. Remove it when the system allows it.
  rm -rf "${HOME}/Library/Containers/com.docker.docker" >>"$LOG_FILE" 2>&1 || true
  if [[ -d "${HOME}/Library/Containers/com.docker.docker" ]]; then
    osascript -e "do shell script \"rm -rf $(printf '%q' "${HOME}/Library/Containers/com.docker.docker")\" with administrator privileges" >>"$LOG_FILE" 2>&1 || true
  fi
  hash -r
  docker_app_present && fail "Docker Desktop is still installed"
  local tool
  for tool in docker kind kubectl helm; do
    if command -v "$tool" >/dev/null 2>&1; then
      fail "${tool} is still installed at $(command -v "$tool")"
    fi
  done
  ok "Docker, kind, kubectl and helm were removed"
}

raise_docker_resources() {
  local sock="${HOME}/Library/Containers/com.docker.docker/Data/backend.sock"
  local mem_gib=0 waited=0
  [[ -S "$sock" ]] || return 0
  curl -sS -X POST --unix-socket "$sock" -H 'Content-Type: application/json' \
    -d '{"vm":{"resources":{"memoryMiB":{"value":15872},"cpus":{"value":10}}}}' \
    "http://localhost/app/settings" >>"$LOG_FILE" 2>&1 || true
  while (( waited < 90 )); do
    mem_gib=$(( $(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0) / 1024 / 1024 / 1024 ))
    (( mem_gib >= MIN_MEM_GIB )) && return 0
    sleep 3
    waited=$((waited + 3))
  done
}

start_docker() {
  if check_docker; then ok "Docker is running"; return 0; fi
  warn "Docker is not running"
  if [[ "$(uname)" == "Darwin" && -d /Applications/Docker.app ]]; then
    info "starting Docker Desktop"
    open -g -a Docker
  fi
  wait_for 180 "waiting for the Docker engine" docker check_docker || fail "Docker did not start. Open Docker Desktop and run the installer again."
}

port_owner_ok() {
  local port="$1"
  if ! nc -z 127.0.0.1 "$port" >/dev/null 2>&1; then return 0; fi
  kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && return 0
  return 1
}

ensure_certs() {
  mkdir -p "$CERT_DIR"
  if [[ -f "$CERT_DIR/ca.crt" && -f "$CERT_DIR/tls.crt" && -f "$CERT_DIR/tls.key" ]]; then
    ok "reusing TLS certificates in ${CERT_DIR}"
    return 0
  fi
  openssl req -x509 -newkey rsa:2048 -nodes -days 825 \
    -keyout "$CERT_DIR/ca.key" -out "$CERT_DIR/ca.crt" \
    -subj "/CN=Run:ai local CA" >>"$LOG_FILE" 2>&1 || fail "could not create the local CA"
  openssl req -newkey rsa:2048 -nodes -keyout "$CERT_DIR/tls.key" -out "$CERT_DIR/tls.csr" \
    -subj "/CN=${DOMAIN}" >>"$LOG_FILE" 2>&1 || fail "could not create the TLS key"
  openssl x509 -req -in "$CERT_DIR/tls.csr" -CA "$CERT_DIR/ca.crt" -CAkey "$CERT_DIR/ca.key" \
    -CAcreateserial -out "$CERT_DIR/tls.crt" -days 825 \
    -extfile <(printf 'subjectAltName=DNS:%s,DNS:*.%s,IP:127.0.0.1' "$DOMAIN" "$DOMAIN") \
    >>"$LOG_FILE" 2>&1 || fail "could not sign the TLS certificate"
  chmod 600 "$CERT_DIR/ca.key" "$CERT_DIR/tls.key"
  ok "TLS certificates written to ${CERT_DIR}"
}

cp_token() {
  KUBECONFIG="$KUBECONFIG_FILE" RUNAI_DOMAIN="$DOMAIN" RUNAI_ADMIN_EMAIL="$ADMIN_EMAIL" python3 - <<'PY'
import base64, hashlib, json, os, secrets, ssl, subprocess, sys, urllib.parse, urllib.request, http.cookiejar

DOMAIN = os.environ.get("RUNAI_DOMAIN", "runai.localhost")
NS = "runai-backend"
EMAIL = os.environ.get("RUNAI_ADMIN_EMAIL", "admin@runai.localhost")
TENANT = "runai"
CTX = ssl._create_unverified_context()

def kubectl(*args):
    return subprocess.check_output(["kubectl", *args], text=True).strip()

def secret(name, key):
    raw = kubectl("get", "secret", name, "-n", NS, "-o", f"jsonpath={{.data.{key}}}")
    return base64.b64decode(raw).decode()

def request(url, data=None, headers=None, method=None):
    body = None
    hdrs = dict(headers or {})
    if isinstance(data, dict):
        body = urllib.parse.urlencode(data).encode()
        hdrs.setdefault("Content-Type", "application/x-www-form-urlencoded")
    req = urllib.request.Request(url, data=body, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(req, context=CTX, timeout=60) as resp:
            return resp.status, resp.geturl(), resp.read()
    except urllib.error.HTTPError as e:
        return e.code, url, e.read()

def main():
    kc = f"https://{DOMAIN}/auth"
    try:
        admin_pw = secret("runai-backend-gen-keycloakx", "KEYCLOAK_ADMIN_PASSWORD")
    except Exception:
        return 1
    status, _, body = request(
        f"{kc}/realms/master/protocol/openid-connect/token",
        {"grant_type": "password", "client_id": "admin-cli", "username": "admin", "password": admin_pw},
    )
    if status != 200:
        return 1
    admin_token = json.loads(body)["access_token"]
    auth = {"Authorization": f"Bearer {admin_token}"}
    q = urllib.parse.urlencode({"exact": "true", "username": EMAIL})
    status, _, body = request(f"{kc}/admin/realms/{TENANT}/users?{q}", headers=auth)
    users = json.loads(body) if status == 200 else []
    if not users:
        return 1
    user_id = users[0]["id"]
    status, _, body = request(f"{kc}/admin/realms/{TENANT}/clients?max=500", headers=auth)
    if status != 200:
        return 1
    clients = json.loads(body)
    base = f"https://{DOMAIN}"
    ranked = []
    for c in clients:
        if not c.get("enabled") or not c.get("standardFlowEnabled"):
            continue
        if str(c.get("clientId", "")).startswith("runai-internal."):
            continue
        redir = None
        for u in c.get("redirectUris") or []:
            if u == base or u.startswith(base + "/"):
                redir = u.rstrip("*")
                break
        if not redir:
            continue
        rank = {"runai-cli": 0, "runai-admin-ui": 1}.get(c["clientId"], 2)
        ranked.append((rank, c, redir))
    if not ranked:
        return 1
    ranked.sort(key=lambda x: x[0])
    _, chosen, redirect = ranked[0]
    client_secret = None
    if not chosen.get("publicClient"):
        status, _, body = request(f"{kc}/admin/realms/{TENANT}/clients/{chosen['id']}/client-secret", headers=auth)
        if status != 200:
            return 1
        client_secret = json.loads(body)["value"]
    verifier = secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    jar = http.cookiejar.CookieJar()
    opener = urllib.request.build_opener(urllib.request.HTTPSHandler(context=CTX), urllib.request.HTTPCookieProcessor(jar))
    imp = urllib.request.Request(
        f"{kc}/admin/realms/{TENANT}/users/{user_id}/impersonation",
        data=b"", headers={**auth, "Content-Type": "application/json"}, method="POST",
    )
    try:
        opener.open(imp, timeout=60).read()
    except Exception:
        return 1
    params = urllib.parse.urlencode({
        "client_id": chosen["clientId"], "redirect_uri": redirect, "response_type": "code",
        "scope": "openid", "state": "local-dev", "code_challenge": challenge, "code_challenge_method": "S256",
    })
    try:
        resp = opener.open(urllib.request.Request(f"{kc}/realms/{TENANT}/protocol/openid-connect/auth?{params}"), timeout=60)
        final = resp.geturl()
    except urllib.error.HTTPError as e:
        final = e.headers.get("Location") or ""
    code = urllib.parse.parse_qs(urllib.parse.urlparse(final).query).get("code", [""])[0]
    if not code:
        return 1
    token_form = {
        "grant_type": "authorization_code", "code": code, "redirect_uri": redirect,
        "client_id": chosen["clientId"], "code_verifier": verifier,
    }
    if client_secret:
        token_form["client_secret"] = client_secret
    status, _, body = request(f"{kc}/realms/{TENANT}/protocol/openid-connect/token", token_form)
    if status != 200:
        return 1
    print(json.loads(body)["access_token"])
    return 0

if __name__ == "__main__":
    sys.exit(main())
PY
}

patch_coredns() {
  local ingress_ip current
  ingress_ip=$(k get svc ingress-nginx-controller -n ingress-nginx -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
  [[ -n "$ingress_ip" ]] || fail "ingress controller has no ClusterIP" ingress-nginx
  current=$(k get configmap coredns -n kube-system -o jsonpath='{.data.Corefile}')
  if [[ "$current" != *"${DOMAIN}:53"* ]]; then
    local new_corefile
    new_corefile="${current}
${DOMAIN}:53 {
    hosts {
        ${ingress_ip} ${DOMAIN}
        fallthrough
    }
    cache 30
}
"
    k patch configmap coredns -n kube-system --type merge \
      -p "{\"data\":{\"Corefile\":$(printf '%s' "$new_corefile" | python3 -c 'import sys,json; print(json.dumps(sys.stdin.read()))')}}" \
      >>"$LOG_FILE" 2>&1 || fail "could not patch CoreDNS"
  fi
  k rollout restart deployment/coredns -n kube-system >>"$LOG_FILE" 2>&1 || true
  k rollout status deployment/coredns -n kube-system --timeout=60s >>"$LOG_FILE" 2>&1 || fail "CoreDNS did not restart" kube-system
  ok "CoreDNS resolves ${DOMAIN} to the ingress controller"
}

fit_control_plane() {
  # Rolling updates need spare requests. Keep the three NATS replicas: JetStream
  # does not survive scaling that cluster down to one replica.
  local sts
  for sts in keycloak runai-backend-postgresql; do
    if k -n runai-backend get sts "$sts" >/dev/null 2>&1; then
      k -n runai-backend patch sts "$sts" --type json \
        -p '[{"op":"replace","path":"/spec/template/spec/containers/0/resources/requests/cpu","value":"200m"},{"op":"replace","path":"/spec/template/spec/containers/0/resources/requests/memory","value":"1Gi"}]' \
        >>"$LOG_FILE" 2>&1 || true
      local pod="${sts}-0"
      local cpu
      cpu="$(k -n runai-backend get pod "$pod" -o jsonpath='{.spec.containers[0].resources.requests.cpu}' 2>/dev/null || true)"
      if [[ -n "$cpu" && "$cpu" != "200m" ]]; then
        k -n runai-backend delete pod "$pod" --wait=false >>"$LOG_FILE" 2>&1 || true
      fi
    fi
  done
  k -n runai-backend rollout status sts/keycloak --timeout=180s >>"$LOG_FILE" 2>&1 || fail "Keycloak did not become ready" runai-backend
  k -n runai-backend rollout status sts/runai-backend-postgresql --timeout=180s >>"$LOG_FILE" 2>&1 || fail "PostgreSQL did not become ready" runai-backend
  k -n runai-backend rollout status sts/runai-backend-nats --timeout=180s >>"$LOG_FILE" 2>&1 || fail "NATS did not become ready" runai-backend
  wait_for 180 "waiting for the login service" ui check_ui || fail "the Run:ai UI did not come back after fitting resources" runai-backend
  ok "control plane requests fitted to this laptop"
}

fit_laptop_resources() {
  local i
  for i in $(seq 1 60); do
    if k -n runai get runaiconfig runai >/dev/null 2>&1; then break; fi
    sleep 2
  done
  k -n runai get runaiconfig runai >/dev/null 2>&1 || fail "RunaiConfig was not created" runai
  python3 - <<'PY' >>"$LOG_FILE" 2>&1 || fail "could not lower resource requests for this laptop" runai
import json, subprocess
crd = json.loads(subprocess.check_output(["kubectl", "-n", "runai", "get", "crd", "runaiconfigs.run.ai", "-o", "json"]))
props = crd["spec"]["versions"][0]["schema"]["openAPIV3Schema"]["properties"]["spec"]["properties"]
patch = {"spec": {}}
for name, schema in props.items():
    if name in ("__internal", "global"):
        continue
    fields = (schema or {}).get("properties") or {}
    entry = {}
    resources = fields.get("resources") or {}
    res_props = resources.get("properties") or {}
    if "requests" in res_props:
        entry["resources"] = {
            "requests": {"cpu": "20m", "memory": "64Mi"},
            "limits": {"cpu": "1", "memory": "1Gi"},
        }
    if "replicas" in fields:
        entry["replicas"] = 1
    if entry:
        patch["spec"][name] = entry
subprocess.check_call(["kubectl", "-n", "runai", "patch", "runaiconfig", "runai", "--type", "merge", "-p", json.dumps(patch)])
PY
  ok "service requests lowered so the cluster fits on this laptop"
}

save_credentials() {
  umask 077
  {
    printf 'URL=%s\n' "$URL"
    printf 'USER=%s\n' "$ADMIN_EMAIL"
    printf 'PASSWORD=%s\n' "$ADMIN_PASSWORD"
    printf 'GATEWAY_URL=%s\n' "$GATEWAY_URL"
    printf 'GATEWAY_KEY_A=%s\n' "$TEAM_A_KEY"
    printf 'GATEWAY_KEY_B=%s\n' "$TEAM_B_KEY"
    printf 'KAGENT_URL=%s\n' "$KAGENT_URL"
    printf 'AGENTGATEWAY_UI_URL=%s\n' "$AGENTGATEWAY_UI_URL"
    printf 'PROMETHEUS_URL=%s\n' "$PROMETHEUS_URL"
  } >"$CREDS_FILE"
}

print_credentials() {
  printf '\n  Run:ai, agentgateway, kagent and Agent Substrate are ready\n\n'
  printf '  URL         %s\n' "$URL"
  printf '  Username    %s\n' "$ADMIN_EMAIL"
  printf '  Password    %s\n' "$ADMIN_PASSWORD"
  printf '  Gateway     %s\n' "$GATEWAY_URL"
  printf '  Team A key  %s\n' "$TEAM_A_KEY"
  printf '  Team B key  %s\n' "$TEAM_B_KEY"
  printf '  kagent      %s\n' "$KAGENT_URL"
  printf '  agentgateway UI  %s\n' "$AGENTGATEWAY_UI_URL"
  printf '  Prometheus  %s\n' "$PROMETHEUS_URL"
  printf '\n  The site uses a local certificate. If the browser warns, continue to the site.\n'
  printf '  A request to the gateway without a key returns 401. Team B has a small token budget.\n'
  printf '  kagent is the agent dashboard. Agent Substrate runs each agent in a gVisor sandbox.\n\n'
}

mac_cpus() {
  sysctl -n hw.ncpu
}

mac_mem_gib() {
  echo $(( $(sysctl -n hw.memsize) / 1073741824 ))
}

require_mac_resources() {
  local cpus mem_gib
  cpus="$(mac_cpus)"
  mem_gib="$(mac_mem_gib)"
  (( cpus >= MIN_CPUS )) || fail "this Mac has ${cpus} CPUs; ${MIN_CPUS} or more are required"
  (( mem_gib >= MIN_MAC_MEM_GIB )) || fail "this Mac has ${mem_gib} GiB memory; ${MIN_MAC_MEM_GIB} GiB or more are required so Docker can use ${MIN_MEM_GIB} GiB"
}

key_hash() {
  printf '%s' "$1" | shasum -a 256 | awk '{print "sha256:" $1}'
}

install_agentgateway() {
  info "installing Gateway API and agentgateway ${AGW_VERSION}"
  kubectl --context "$CONTEXT" apply --server-side --force-conflicts \
    -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/v${GWAPI_VERSION}/standard-install.yaml" \
    >>"$LOG_FILE" 2>&1 || fail "could not install the Gateway API"
  helm upgrade -i agentgateway-crds oci://cr.agentgateway.dev/charts/agentgateway-crds \
    --kube-context "$CONTEXT" --namespace agentgateway-system --create-namespace \
    --version "$AGW_VERSION" >>"$LOG_FILE" 2>&1 || fail "could not install the agentgateway CRDs"
  helm upgrade -i agentgateway oci://cr.agentgateway.dev/charts/agentgateway \
    --kube-context "$CONTEXT" --namespace agentgateway-system \
    --version "$AGW_VERSION" --wait --timeout 5m >>"$LOG_FILE" 2>&1 \
    || fail "could not install the agentgateway control plane"

  k create namespace agentgateway-demo --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  k apply -f - >>"$LOG_FILE" 2>&1 <<'YAML' || fail "could not deploy the local mock model"
apiVersion: apps/v1
kind: Deployment
metadata:
  name: httpbun
  namespace: agentgateway-demo
spec:
  replicas: 1
  selector:
    matchLabels:
      app: httpbun
  template:
    metadata:
      labels:
        app: httpbun
    spec:
      containers:
        - name: httpbun
          image: sharat87/httpbun
          env:
            - name: HTTPBUN_BIND
              value: "0.0.0.0:3090"
          ports:
            - containerPort: 3090
          resources:
            requests:
              cpu: 20m
              memory: 32Mi
---
apiVersion: v1
kind: Service
metadata:
  name: httpbun
  namespace: agentgateway-demo
spec:
  selector:
    app: httpbun
  ports:
    - port: 3090
      targetPort: 3090
YAML
  k -n agentgateway-demo rollout status deploy/httpbun --timeout=180s >>"$LOG_FILE" 2>&1 \
    || fail "the local mock model did not start"

  local hash_a hash_b
  hash_a="$(key_hash "$TEAM_A_KEY")"
  hash_b="$(key_hash "$TEAM_B_KEY")"
  k -n agentgateway-system create secret tls agentgateway-tls \
    --cert="$CERT_DIR/tls.crt" --key="$CERT_DIR/tls.key" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 \
    || fail "could not store the gateway certificate"

  k apply -f - >>"$LOG_FILE" 2>&1 <<YAML || fail "could not configure the agent gateway"
apiVersion: agentgateway.dev/v1alpha1
kind: AgentgatewayParameters
metadata:
  name: local-gateway
  namespace: agentgateway-system
spec:
  rawConfig:
    config:
      adminAddr: 0.0.0.0:15000
  service:
    spec:
      type: ClusterIP
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: agentgateway-proxy
  namespace: agentgateway-system
spec:
  gatewayClassName: agentgateway
  infrastructure:
    parametersRef:
      name: local-gateway
      group: agentgateway.dev
      kind: AgentgatewayParameters
  listeners:
    - name: http
      protocol: HTTP
      port: 80
      allowedRoutes:
        namespaces:
          from: Same
---
apiVersion: agentgateway.dev/v1alpha1
kind: AgentgatewayBackend
metadata:
  name: local-model
  namespace: agentgateway-system
spec:
  ai:
    provider:
      openai:
        model: local-demo
      host: httpbun.agentgateway-demo.svc.cluster.local
      port: 3090
      path: /llm/chat/completions
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: local-model
  namespace: agentgateway-system
spec:
  parentRefs:
    - name: agentgateway-proxy
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /v1/chat/completions
      backendRefs:
        - name: local-model
          group: agentgateway.dev
          kind: AgentgatewayBackend
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: demo-keys
  namespace: agentgateway-system
  labels:
    app: runai-local-gateway
data:
  team-a: |
    {"keyHash":"${hash_a}","metadata":{"team":"team-a"}}
  team-b: |
    {"keyHash":"${hash_b}","metadata":{"team":"team-b"}}
---
apiVersion: agentgateway.dev/v1alpha1
kind: AgentgatewayPolicy
metadata:
  name: demo-keys
  namespace: agentgateway-system
spec:
  targetRefs:
    - group: gateway.networking.k8s.io
      kind: Gateway
      name: agentgateway-proxy
  traffic:
    apiKeyAuthentication:
      mode: Strict
      configMapSelector:
        matchLabels:
          app: runai-local-gateway
---
apiVersion: agentgateway.dev/v1alpha1
kind: AgentgatewayPolicy
metadata:
  name: demo-token-budget
  namespace: agentgateway-system
spec:
  targetRefs:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      name: local-model
  traffic:
    rateLimit:
      conditional:
        - condition: apiKey.team == "team-a"
          policy:
            local:
              - tokens: 100000
                unit: Minutes
        - condition: apiKey.team == "team-b"
          policy:
            local:
              - tokens: 40
                unit: Minutes
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: agentgateway
  namespace: agentgateway-system
spec:
  ingressClassName: nginx
  tls:
    - hosts:
        - ${GATEWAY_DOMAIN}
      secretName: agentgateway-tls
  rules:
    - host: ${GATEWAY_DOMAIN}
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: agentgateway-proxy
                port:
                  number: 80
YAML

  k -n agentgateway-system rollout status deploy/agentgateway --timeout=180s >>"$LOG_FILE" 2>&1 || true
  wait_for 180 "waiting for the agent gateway proxy" agentgateway-system check_gateway_proxy \
    || fail "the agent gateway proxy did not start"
  ok "agentgateway is installed at https://${GATEWAY_DOMAIN}"
}

check_gateway_proxy() {
  k -n agentgateway-system get deploy agentgateway-proxy >/dev/null 2>&1 || return 1
  [[ "$(k -n agentgateway-system get deploy agentgateway-proxy -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)" == "1" ]]
}

gateway_status() {
  local key="$1"
  local body="$2"
  local code
  if [[ -n "$key" ]]; then
    code="$(curl -sk -o /tmp/runai-gateway-body -w '%{http_code}' --max-time 20 \
      -H "Authorization: Bearer ${key}" -H 'Content-Type: application/json' \
      -d "$body" "$GATEWAY_URL" || true)"
  else
    code="$(curl -sk -o /tmp/runai-gateway-body -w '%{http_code}' --max-time 20 \
      -H 'Content-Type: application/json' -d "$body" "$GATEWAY_URL" || true)"
  fi
  printf '%s' "${code:-000}"
}

verify_agentgateway() {
  local body code i ready=0
  body='{"model":"local-demo","messages":[{"role":"user","content":"demo"}],"httpbun":{"content":"agentgateway demo response with enough tokens to count"}}'
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    code="$(gateway_status "" "$body")"
    if [[ "$code" == "401" ]]; then ready=1; break; fi
    sleep 2
  done
  [[ "$ready" == "1" ]] || fail "the gateway did not reject a request without an API key"
  code="$(gateway_status "$TEAM_A_KEY" "$body")"
  [[ "$code" == "200" ]] || fail "team A could not call the local model through the gateway"
  grep -q 'agentgateway demo response' /tmp/runai-gateway-body || fail "the gateway did not return the local model response"
  for i in 1 2 3 4 5 6 7 8; do
    code="$(gateway_status "$TEAM_B_KEY" "$body")"
    if [[ "$code" == "429" ]]; then
      ok "gateway demo passed: missing key 401, team A 200, team B budget 429"
      return 0
    fi
    [[ "$code" == "200" ]] || fail "team B gateway call returned ${code}"
  done
  fail "team B did not reach the token budget"
}

ensure_kubectl_ate() {
  local dest="${STATE_DIR}/bin/kubectl-ate"
  local os arch
  mkdir -p "${STATE_DIR}/bin"
  export PATH="${STATE_DIR}/bin:${PATH}"
  if [[ -x "$dest" ]]; then
    return 0
  fi
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m)"
  [[ "$arch" == "x86_64" ]] && arch="amd64"
  [[ "$arch" == "aarch64" ]] && arch="arm64"
  curl -fsSL -o "$dest" \
    "https://github.com/kagent-dev/substrate/releases/download/v${KAGENT_VERSION}/kubectl-ate-${os}-${arch}" \
    >>"$LOG_FILE" 2>&1 || fail "could not download kubectl-ate"
  chmod 755 "$dest"
  kubectl ate --help >>"$LOG_FILE" 2>&1 || fail "kubectl could not run the kubectl-ate plugin"
}

ensure_ca_pool() {
  local name="$1" ns="$2" key_type="$3"
  if k -n "$ns" get secret "$name" >/dev/null 2>&1; then
    return 0
  fi
  kubectl ate --context "$CONTEXT" admin make-ca-pool --ca-id=1 --key-type="$key_type" \
    --name="$name" --secret-namespace="$ns" >>"$LOG_FILE" 2>&1 \
    || fail "could not create the ${name} identity pool"
}

ensure_jwt_pool() {
  local name="$1" ns="$2"
  if k -n "$ns" get secret "$name" >/dev/null 2>&1; then
    return 0
  fi
  kubectl ate --context "$CONTEXT" admin make-jwt-pool --key-id=1 \
    --name="$name" --secret-namespace="$ns" >>"$LOG_FILE" 2>&1 \
    || fail "could not create the ${name} identity token pool"
}

schema_ready() {
  local schema="$1"
  k exec -n kagent deploy/postgres -- \
    psql -U postgres -d kagent -tAc "select 1 from information_schema.schemata where schema_name='${schema}'" 2>/dev/null \
    | grep -qx '1'
}

fit_for_agents() {
  # kagent and Agent Substrate need spare requests. The Run:ai control plane
  # already fills this laptop, so lower the remaining control-plane requests.
  # Roll one pod at a time: a surge on a full node leaves the replacement Pending.
  python3 - <<'PY' >>"$LOG_FILE" 2>&1 || fail "could not free memory for kagent and Agent Substrate" runai-backend
import json, subprocess, time

def kubectl(*args):
    return subprocess.check_output(["kubectl", *args], text=True)

def parse_mem(value):
    value = str(value or "0")
    if value.endswith("Ki"):
        return int(float(value[:-2]) * 1024)
    if value.endswith("Mi"):
        return int(float(value[:-2]) * 1024 * 1024)
    if value.endswith("Gi"):
        return int(float(value[:-2]) * 1024 * 1024 * 1024)
    try:
        return int(value)
    except ValueError:
        return 0

def parse_cpu(value):
    value = str(value or "0")
    if value.endswith("m"):
        return int(value[:-1])
    try:
        return int(float(value) * 1000)
    except ValueError:
        return 0

deploys = json.loads(kubectl("-n", "runai-backend", "get", "deploy", "-o", "json"))["items"]
changed = []
for deploy in deploys:
    name = deploy["metadata"]["name"]
    containers = deploy["spec"]["template"]["spec"].get("containers") or []
    ops = []
    for index, container in enumerate(containers):
        requests = ((container.get("resources") or {}).get("requests") or {})
        current_mem = parse_mem(requests.get("memory"))
        target_mem = 256 * 1024 * 1024 if name.endswith("metrics-service") else 128 * 1024 * 1024
        if current_mem > target_mem:
            ops.append({
                "op": "replace",
                "path": f"/spec/template/spec/containers/{index}/resources/requests/memory",
                "value": "256Mi" if target_mem == 256 * 1024 * 1024 else "128Mi",
            })
        if name.endswith("notifications-service") and parse_cpu(requests.get("cpu")) > 200:
            ops.append({
                "op": "replace",
                "path": f"/spec/template/spec/containers/{index}/resources/requests/cpu",
                "value": "200m",
            })
    if not ops:
        continue
    subprocess.check_call([
        "kubectl", "-n", "runai-backend", "patch", "deploy", name, "--type", "json",
        "-p", json.dumps([
            {"op": "replace", "path": "/spec/strategy/rollingUpdate/maxSurge", "value": 0},
            {"op": "replace", "path": "/spec/strategy/rollingUpdate/maxUnavailable", "value": 1},
        ] + ops),
    ])
    changed.append(name)

for name in changed:
    subprocess.check_call([
        "kubectl", "-n", "runai-backend", "rollout", "status", f"deploy/{name}", "--timeout=180s",
    ])

deadline = time.time() + 180
while time.time() < deadline:
    node = json.loads(kubectl("get", "node", "-o", "json"))["items"][0]
    alloc = parse_mem(node["status"]["allocatable"]["memory"])
    pods = json.loads(kubectl("get", "pods", "-A", "-o", "json"))["items"]
    used = 0
    pending = 0
    for pod in pods:
        phase = pod["status"].get("phase")
        if phase in ("Succeeded", "Failed"):
            continue
        if phase == "Pending":
            pending += 1
        for container in pod["spec"].get("containers") or []:
            used += parse_mem(((container.get("resources") or {}).get("requests") or {}).get("memory"))
    if alloc - used >= 2 * 1024 * 1024 * 1024 and pending == 0:
        break
    time.sleep(3)
else:
    raise SystemExit("memory requests did not leave room for kagent")
PY
  ok "memory requests leave room for kagent and Agent Substrate"
}

keep_laptop_schedulable() {
  # A reinstall restarts Keycloak. Agent Substrate's second API replica and the
  # restored metrics request can take the memory Keycloak needs to start again.
  local deploy
  for deploy in ate-api-server ate-idp-server; do
    if k -n ate-system get deploy "$deploy" >/dev/null 2>&1; then
      k -n ate-system scale deploy "$deploy" --replicas=1 >>"$LOG_FILE" 2>&1 || true
    fi
  done
  if k -n runai-backend get deploy runai-backend-metrics-service >/dev/null 2>&1; then
    local current
    current="$(k -n runai-backend get deploy runai-backend-metrics-service -o jsonpath='{.spec.template.spec.containers[0].resources.requests.memory}')"
    if [[ "$current" != "256Mi" ]]; then
      k -n runai-backend patch deploy runai-backend-metrics-service --type json \
        -p '[{"op":"replace","path":"/spec/template/spec/containers/0/resources/requests/memory","value":"256Mi"}]' \
        >>"$LOG_FILE" 2>&1 || true
      k -n runai-backend delete pod -l app.kubernetes.io/name=metrics-service --wait=false >>"$LOG_FILE" 2>&1 || true
    fi
  fi
  if k -n runai-backend get sts keycloak >/dev/null 2>&1; then
    k -n runai-backend rollout status sts/keycloak --timeout=180s >>"$LOG_FILE" 2>&1 \
      || fail "Keycloak did not become ready" runai-backend
  fi
}

install_kagent() {
  info "installing kagent and Agent Substrate ${KAGENT_VERSION}"
  command -v jq >/dev/null 2>&1 || fail "jq is required to install kagent"
  ensure_kubectl_ate
  keep_laptop_schedulable
  fit_for_agents

  helm upgrade --install kagent-crds oci://ghcr.io/kagent-dev/kagent/helm/kagent-crds \
    --kube-context "$CONTEXT" --version "$KAGENT_VERSION" \
    --namespace kagent --create-namespace --wait >>"$LOG_FILE" 2>&1 \
    || fail "could not install the kagent CRDs"
  helm upgrade --install substrate-crds oci://ghcr.io/kagent-dev/substrate/helm/substrate-crds \
    --kube-context "$CONTEXT" --version "$KAGENT_VERSION" \
    --namespace ate-system --create-namespace --wait >>"$LOG_FILE" 2>&1 \
    || fail "could not install the Agent Substrate CRDs"

  k create namespace podcertificate-controller-system --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  local pool
  for pool in service-dns-ca-pool postgres-ca-pool pod-identity-ca-pool; do
    ensure_ca_pool "$pool" podcertificate-controller-system ED25519
  done
  ensure_jwt_pool actor-id-jwt-pool ate-system
  ensure_ca_pool actor-id-ca-pool ate-system ED25519
  ensure_ca_pool egress-mitm-ca-pool ate-system ECDSAP256

  local actor_id_ca_root k8s_issuer
  actor_id_ca_root="$(k get secret actor-id-ca-pool -n ate-system -o jsonpath='{.data.pool}' | base64 --decode \
    | jq -r '.CAs[0].RootCertificateDER' | base64 --decode | openssl x509 -inform der -outform pem)"
  k create secret generic actor-id-ca-certs -n ate-system \
    --from-literal=ca.crt="${actor_id_ca_root}" --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 \
    || fail "could not store the actor identity certificate"
  k8s_issuer="$(k get --raw /.well-known/openid-configuration | jq -r .issuer)"
  k create configmap ate-api-authentication -n ate-system \
    --from-literal=authentication.yaml="jwtProviders:
- name: kubernetes
  issuer: ${k8s_issuer}
  audiences: [api.ate-system.svc]
  certificateAuthorityFile: /var/run/secrets/kubernetes.io/serviceaccount/ca.crt
  discoveryTokenFile: /var/run/secrets/kubernetes.io/serviceaccount/token
" --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 \
    || fail "could not configure Agent Substrate authentication"

  helm upgrade --install substrate-podcert oci://ghcr.io/kagent-dev/substrate/helm/substrate-podcert \
    --kube-context "$CONTEXT" --version "$KAGENT_VERSION" \
    --namespace podcertificate-controller-system --wait --timeout 5m >>"$LOG_FILE" 2>&1 \
    || fail "could not install the Agent Substrate certificate controller"

  k apply -f - >>"$LOG_FILE" 2>&1 <<'YAML' || fail "could not start the local kagent database"
apiVersion: apps/v1
kind: Deployment
metadata:
  name: postgres
  namespace: kagent
spec:
  selector:
    matchLabels:
      app: postgres
  template:
    metadata:
      labels:
        app: postgres
    spec:
      containers:
        - name: postgres
          image: postgres:18-alpine
          env:
            - name: POSTGRES_PASSWORD
              value: dev-admin-password
            - name: POSTGRES_DB
              value: kagent
          ports:
            - containerPort: 5432
          readinessProbe:
            exec:
              command: ["pg_isready", "-h", "127.0.0.1", "-U", "postgres", "-d", "kagent"]
            periodSeconds: 2
          resources:
            requests:
              cpu: 50m
              memory: 128Mi
---
apiVersion: v1
kind: Service
metadata:
  name: postgres
  namespace: kagent
spec:
  selector:
    app: postgres
  ports:
    - port: 5432
YAML
  k rollout status deploy/postgres -n kagent --timeout=180s >>"$LOG_FILE" 2>&1 \
    || fail "the local kagent database did not start"

  local setup_dir="${STATE_DIR}/kagent-setup"
  mkdir -p "$setup_dir"
  if ! schema_ready kagent; then
    curl -fsSL -o "${setup_dir}/kagent-setup.sql" \
      "https://raw.githubusercontent.com/kagent-dev/kagent/refs/tags/v${KAGENT_VERSION}/go/core/pkg/postgressetup/setup.sql" \
      >>"$LOG_FILE" 2>&1 || fail "could not download the kagent database setup"
    k exec -i -n kagent deploy/postgres -- \
      env KAGENT_OWNER_PASSWORD=dev-kagent-owner KAGENT_READWRITE_PASSWORD=dev-kagent-rw \
      psql -U postgres -d kagent --no-psqlrc --set=ON_ERROR_STOP=1 --single-transaction \
      --set=kagent_schema=kagent \
      --set=kagent_owner_role=kagent_owner --set=kagent_owner_user=kagent_owner_user \
      --set=kagent_readwrite_role=kagent_readwrite --set=kagent_readwrite_user=kagent_readwrite_user \
      --command='\getenv kagent_owner_password KAGENT_OWNER_PASSWORD' \
      --command='\getenv kagent_readwrite_password KAGENT_READWRITE_PASSWORD' \
      --file=/dev/stdin <"${setup_dir}/kagent-setup.sql" >>"$LOG_FILE" 2>&1 \
      || fail "could not prepare the kagent database schema"
  fi
  if ! schema_ready substrate; then
    curl -fsSL -o "${setup_dir}/substrate-setup.sql" \
      "https://raw.githubusercontent.com/kagent-dev/substrate/refs/tags/v${KAGENT_VERSION}/pkg/postgressetup/setup.sql" \
      >>"$LOG_FILE" 2>&1 || fail "could not download the Agent Substrate database setup"
    k exec -i -n kagent deploy/postgres -- \
      env SUBSTRATE_OWNER_PASSWORD=dev-substrate-owner SUBSTRATE_READWRITE_PASSWORD=dev-substrate-rw \
      psql -U postgres -d kagent --no-psqlrc --set=ON_ERROR_STOP=1 --single-transaction \
      --set=substrate_schema=substrate \
      --set=substrate_owner_role=substrate_owner --set=substrate_owner_user=substrate_owner_user \
      --set=substrate_readwrite_role=substrate_readwrite --set=substrate_readwrite_user=substrate_readwrite_user \
      --command='\getenv substrate_owner_password SUBSTRATE_OWNER_PASSWORD' \
      --command='\getenv substrate_readwrite_password SUBSTRATE_READWRITE_PASSWORD' \
      --file=/dev/stdin <"${setup_dir}/substrate-setup.sql" >>"$LOG_FILE" 2>&1 \
      || fail "could not prepare the Agent Substrate database schema"
  fi

  local db="postgres.kagent.svc:5432/kagent?sslmode=disable"
  k create secret generic kagent-postgres-owner -n kagent \
    --from-literal=ownerConnectionString="postgresql://kagent_owner_user:dev-kagent-owner@${db}" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  k create secret generic kagent-postgres-readwrite -n kagent \
    --from-literal=readWriteConnectionString="postgresql://kagent_readwrite_user:dev-kagent-rw@${db}" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  k create secret generic substrate-postgres-owner -n ate-system \
    --from-literal=ownerConnectionString="postgresql://substrate_owner_user:dev-substrate-owner@${db}" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  k create secret generic substrate-postgres-readwrite -n ate-system \
    --from-literal=readWriteConnectionString="postgresql://substrate_readwrite_user:dev-substrate-rw@${db}" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1

  k create secret generic kagent-rustfs-credentials -n ate-system \
    --from-literal=AWS_ACCESS_KEY_ID=rustfsadmin \
    --from-literal=AWS_SECRET_ACCESS_KEY=rustfsadmin \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1

  helm upgrade --install substrate-atelet oci://ghcr.io/kagent-dev/substrate/helm/substrate-atelet \
    --kube-context "$CONTEXT" --version "$KAGENT_VERSION" --namespace ate-system \
    --server-side=true --force-conflicts \
    --wait --timeout 10m -f - >>"$LOG_FILE" 2>&1 <<'EOF' || fail "could not install the Agent Substrate node agent"
preview:
  - PerTemplateSnapshotLocation
  - GoldenEgressPolicy
objectStore:
  backend: s3
  endpoint: http://rustfs.ate-system.svc:9000
  region: us-east-1
  pathStyle: true
  credentialsSecret: kagent-rustfs-credentials
EOF
  k rollout status daemonset/atelet -n ate-system --timeout=5m >>"$LOG_FILE" 2>&1 \
    || fail "the Agent Substrate node agent did not start"

  helm upgrade --install substrate oci://ghcr.io/kagent-dev/substrate/helm/substrate \
    --kube-context "$CONTEXT" --version "$KAGENT_VERSION" --namespace ate-system \
    --server-side=true --force-conflicts \
    --timeout 10m -f - >>"$LOG_FILE" 2>&1 <<'EOF' || fail "could not install the Agent Substrate control plane"
atelet:
  enabled: false
preview:
  - PerTemplateSnapshotLocation
  - GoldenEgressPolicy
ateApi:
  authorization:
    bootstrapOwners:
      - spiffe://cluster.local/ns/kagent/sa/kagent-controller
      - system:serviceaccount:ate-system:ate-client
atenetRouter:
  ingressAllowedSPIFFEIDs:
    - spiffe://cluster.local/ns/kagent/sa/kagent-controller
credentialProvider:
  namespacePolicies:
    - atespace: kagent
      allowedNamespaces: [kagent]
EOF
  keep_laptop_schedulable
  k -n ate-system rollout status deploy/ate-api-server --timeout=180s >>"$LOG_FILE" 2>&1 \
    || fail "the Agent Substrate API server did not start" ate-system
  k -n ate-system rollout status deploy/ate-controller --timeout=180s >>"$LOG_FILE" 2>&1 \
    || fail "the Agent Substrate controller did not start" ate-system

  local model_key="${OPENAI_API_KEY:-local-demo-unused}"
  if [[ -n "${OPENAI_API_KEY:-}" ]] || ! k -n kagent get secret kagent-openai >/dev/null 2>&1; then
    k create secret generic kagent-openai -n kagent \
      --from-literal=OPENAI_API_KEY="$model_key" \
      --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 \
      || fail "could not store the kagent model key"
  fi
  k label namespace kagent ate.dev/api-access=true --overwrite >>"$LOG_FILE" 2>&1

  helm upgrade --install kagent oci://ghcr.io/kagent-dev/kagent/helm/kagent \
    --kube-context "$CONTEXT" --version "$KAGENT_VERSION" --namespace kagent --timeout 12m \
    --server-side=true --force-conflicts \
    -f - >>"$LOG_FILE" 2>&1 <<EOF || fail "could not install kagent"
config:
  server:
    grpcReflection: true
controller:
  substrateClientCertificate:
    enabled: true
substrateWorkerPool:
  create: true
  workerImage: "ghcr.io/kagent-dev/substrate/ateworker-gvisor:v${KAGENT_VERSION}"
harnesses:
  enabled: true
EOF
  k rollout status deployment/kagent-controller -n kagent --timeout=300s >>"$LOG_FILE" 2>&1 \
    || fail "the kagent controller did not start"

  k -n kagent create secret tls kagent-tls \
    --cert="$CERT_DIR/tls.crt" --key="$CERT_DIR/tls.key" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 \
    || fail "could not store the kagent certificate"
  k apply -f - >>"$LOG_FILE" 2>&1 <<'YAML' || fail "could not publish the kagent dashboard"
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: kagent-ui
  namespace: kagent
spec:
  ingressClassName: nginx
  tls:
    - hosts:
        - kagent.runai.localhost
      secretName: kagent-tls
  rules:
    - host: kagent.runai.localhost
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: kagent-ui
                port:
                  number: 8080
YAML
  ok "kagent and Agent Substrate are installed"
}

publish_component_uis() {
  [[ -f "$CERT_DIR/tls.crt" && -f "$CERT_DIR/tls.key" ]] || fail "the local TLS certificate is missing"

  k -n agentgateway-system create secret tls agentgateway-tls \
    --cert="$CERT_DIR/tls.crt" --key="$CERT_DIR/tls.key" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 \
    || fail "could not store the agentgateway certificate"
  k apply -f - >>"$LOG_FILE" 2>&1 <<'YAML' || fail "could not publish the agentgateway UI"
apiVersion: v1
kind: Service
metadata:
  name: agentgateway-ui
  namespace: agentgateway-system
spec:
  selector:
    app.kubernetes.io/name: agentgateway-proxy
    gateway.networking.k8s.io/gateway-name: agentgateway-proxy
  ports:
    - name: ui
      port: 15000
      targetPort: 15000
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: agentgateway-ui
  namespace: agentgateway-system
spec:
  ingressClassName: nginx
  tls:
    - hosts:
        - agentgateway.runai.localhost
      secretName: agentgateway-tls
  rules:
    - host: agentgateway.runai.localhost
      http:
        paths:
          - path: /ui
            pathType: Prefix
            backend:
              service:
                name: agentgateway-ui
                port:
                  number: 15000
          - path: /api
            pathType: Prefix
            backend:
              service:
                name: agentgateway-ui
                port:
                  number: 15000
YAML

  k -n monitoring create secret tls prometheus-tls \
    --cert="$CERT_DIR/tls.crt" --key="$CERT_DIR/tls.key" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 \
    || fail "could not store the Prometheus certificate"
  k apply -f - >>"$LOG_FILE" 2>&1 <<'YAML' || fail "could not publish the Prometheus UI"
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: prometheus-ui
  namespace: monitoring
spec:
  ingressClassName: nginx
  tls:
    - hosts:
        - prometheus.runai.localhost
      secretName: prometheus-tls
  rules:
    - host: prometheus.runai.localhost
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: prometheus-operator-kube-p-prometheus
                port:
                  number: 9090
YAML
}

verify_component_uis() {
  local code=""
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do
    code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 8 "$AGENTGATEWAY_UI_URL" || true)"
    [[ "$code" == "200" ]] && break
    sleep 2
  done
  [[ "$code" == "200" ]] || fail "the agentgateway UI did not answer"
  for i in 1 2 3 4 5 6 7 8 9 10; do
    code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 8 "$PROMETHEUS_URL" || true)"
    [[ "$code" == "200" || "$code" == "302" ]] && break
    sleep 2
  done
  [[ "$code" == "200" || "$code" == "302" ]] || fail "the Prometheus UI did not answer"
  ok "agentgateway UI and Prometheus UI are ready"
}

verify_kagent() {
  local code=""
  local i
  # Completed Job pods never become Ready, so wait only for pods that are still running.
  k wait pods --all -n kagent --field-selector=status.phase=Running --for=condition=Ready --timeout=300s >>"$LOG_FILE" 2>&1 \
    || fail "kagent pods are not ready" kagent
  k wait pods --all -n ate-system --field-selector=status.phase=Running --for=condition=Ready --timeout=300s >>"$LOG_FILE" 2>&1 \
    || fail "Agent Substrate pods are not ready" ate-system
  for i in 1 2 3 4 5 6 7 8 9 10; do
    code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 8 "$KAGENT_URL/" || true)"
    [[ "$code" == "200" ]] && break
    sleep 2
  done
  [[ "$code" == "200" ]] || fail "the kagent dashboard did not answer"
  ok "kagent dashboard is ready at ${KAGENT_URL}"
}

do_install() {
  LOG_FILE="${LOG_DIR}/full-install-$(date +%Y%m%d-%H%M%S).log"
  ln -sf "$LOG_FILE" "${LOG_DIR}/latest.log"
  banner "log: ${LOG_FILE}"

  require_mac_resources

  step_begin "Installing required tools"
  ensure_prerequisites
  need_tools
  ok "found docker, kind, kubectl, helm, python3"
  start_docker
  configure_docker_resources
  raise_docker_resources
  local cpus mem_gib disk_gib
  cpus=$(docker info --format '{{.NCPU}}' 2>/dev/null || echo 0)
  mem_gib=$(( $(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0) / 1024 / 1024 / 1024 ))
  disk_gib=$(df -g "$HOME" | awk 'NR==2{print $4}')
  (( cpus >= MIN_CPUS )) || fail "Docker has ${cpus} CPUs; ${MIN_CPUS} or more are required"
  (( mem_gib >= MIN_MEM_GIB )) || fail "Docker has ${mem_gib} GiB memory; ${MIN_MEM_GIB} GiB or more are required"
  (( disk_gib >= MIN_DISK_GIB )) || fail "only ${disk_gib} GiB free on disk; ${MIN_DISK_GIB} GiB needed"
  ok "Docker ${cpus} CPUs, ${mem_gib} GiB, disk ${disk_gib} GiB free"
  port_owner_ok 80 || fail "port 80 is already in use"
  port_owner_ok 443 || fail "port 443 is already in use"
  ok "ports 80 and 443 are available for the local UI"
  step_end

  step_begin "Creating the local Kubernetes cluster"
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
    ok "cluster ${CLUSTER} already exists, reusing it"
  else
    local kind_cfg="${STATE_DIR}/kind.yaml"
    cat >"$kind_cfg" <<'YAML'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
  - role: control-plane
    kubeadmConfigPatches:
      - |
        kind: InitConfiguration
        nodeRegistration:
          kubeletExtraArgs:
            node-labels: "ingress-ready=true"
    extraPortMappings:
      - containerPort: 80
        hostPort: 80
        protocol: TCP
      - containerPort: 443
        hostPort: 443
        protocol: TCP
YAML
    run_live kind "creating kind cluster ${CLUSTER}" \
      kind create cluster --name "$CLUSTER" --config "$kind_cfg" --image "$KIND_NODE_IMAGE" --kubeconfig "$KUBECONFIG_FILE" --wait 180s \
      || fail "kind could not create the cluster"
  fi
  kind export kubeconfig --name "$CLUSTER" --kubeconfig "$KUBECONFIG_FILE" >>"$LOG_FILE" 2>&1
  wait_for 180 "waiting for the node to become Ready" kind check_nodes || fail "the node did not become Ready"
  local kube_minor
  kube_minor="$(k version -o json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["serverVersion"]["minor"])' 2>/dev/null || echo 0)"
  kube_minor="${kube_minor%%[!0-9]*}"
  (( kube_minor >= 37 )) || fail "the cluster is Kubernetes 1.${kube_minor}; kagent needs Kubernetes 1.37 or later. Delete everything and install again."
  k api-resources --api-group=certificates.k8s.io 2>/dev/null | grep -q podcertificaterequests \
    || fail "this cluster does not serve PodCertificateRequest, which Agent Substrate needs"
  keep_laptop_schedulable
  step_end

  step_begin "Installing the ingress controller"
  if ! k -n ingress-nginx get deploy ingress-nginx-controller >/dev/null 2>&1; then
    run_live ingress-nginx "applying ingress-nginx" kubectl --context "$CONTEXT" apply -f "$INGRESS_MANIFEST" \
      || fail "could not install ingress-nginx" ingress-nginx
  else
    ok "ingress-nginx is already installed"
  fi
  wait_for 240 "waiting for ingress-nginx" ingress-nginx check_ingress || fail "ingress-nginx is not running" ingress-nginx
  k -n ingress-nginx patch configmap ingress-nginx-controller --type merge \
    -p '{"data":{"worker-processes":"2"}}' >>"$LOG_FILE" 2>&1 || true
  step_end

  step_begin "Installing Prometheus"
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >>"$LOG_FILE" 2>&1 || true
  helm repo update prometheus-community >>"$LOG_FILE" 2>&1 || fail "could not update the Prometheus chart repository"
  run_live monitoring "installing kube-prometheus-stack" \
    helm upgrade --install prometheus-operator prometheus-community/kube-prometheus-stack \
      --kube-context "$CONTEXT" --namespace monitoring --create-namespace \
      --set grafana.enabled=false --set alertmanager.enabled=false \
      --set nodeExporter.enabled=false --set kubeStateMetrics.enabled=true \
      --set prometheus.prometheusSpec.serviceMonitorSelectorNilUsesHelmValues=false \
      --set prometheus.prometheusSpec.podMonitorSelectorNilUsesHelmValues=false \
      --timeout 10m \
    || fail "could not install Prometheus" monitoring
  wait_for 300 "waiting for Prometheus pods" monitoring check_prom || fail "Prometheus pods are not healthy" monitoring
  step_end

  step_begin "Installing simulated GPUs"
  local node
  for node in $(k get nodes -o name); do
    k label "$node" run.ai/simulated-gpu-node-pool=default --overwrite >>"$LOG_FILE" 2>&1 || fail "could not label ${node}"
  done
  run_live gpu-operator "installing fake-gpu-operator" \
    helm upgrade --install fake-gpu-operator oci://ghcr.io/run-ai/fake-gpu-operator/fake-gpu-operator \
      --kube-context "$CONTEXT" --namespace gpu-operator --create-namespace --version 0.2.1 \
      --set gpuOperator.enabled=false --set nvidiaDraDriver.enabled=false \
      --set prometheus.url=http://prometheus-operated.monitoring:9090 \
      --set "topology.nodePools.default.gpuProduct=${GPU_PRODUCT}" \
      --set "topology.nodePools.default.gpuCount=${GPU_COUNT}" \
      --set "topology.nodePools.default.gpuMemory=${GPU_MEMORY_MIB}" \
      --set environment.resourceReservationNamespace=runai-reservation \
      --timeout 10m \
    || fail "could not install fake-gpu-operator" gpu-operator
  wait_for 300 "waiting for fake-gpu-operator" gpu-operator check_fgo || fail "fake-gpu-operator is not healthy" gpu-operator
  wait_for 300 "waiting for ${GPU_COUNT} simulated GPUs" gpu check_gpus || fail "simulated GPUs did not appear" gpu-operator
  ok "node reports $(live_status gpu)"
  step_end

  step_begin "Creating TLS certificates and namespaces"
  ensure_certs
  k create namespace runai-backend --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  k create namespace runai --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  k -n runai-backend create secret tls runai-backend-tls --cert="$CERT_DIR/tls.crt" --key="$CERT_DIR/tls.key" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 || fail "could not store the TLS secret"
  k -n runai-backend create secret generic runai-ca-cert --from-file=runai-ca.pem="$CERT_DIR/ca.crt" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  k -n runai create secret generic runai-ca-cert --from-file=runai-ca.pem="$CERT_DIR/ca.crt" \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  k -n runai label secret runai-ca-cert run.ai/cluster-wide=true run.ai/name=runai-ca-cert --overwrite >>"$LOG_FILE" 2>&1 \
    || fail "could not mark the CA certificate for project namespaces"
  k -n runai create secret docker-registry runai-reg-creds \
    --docker-server=runai-local --docker-username=local --docker-password=local \
    --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1
  ok "namespaces runai-backend and runai are ready"
  step_end

  step_begin "Installing the Run:ai control plane"
  helm repo add runai-oss "$HELM_REPO" --force-update >>"$LOG_FILE" 2>&1 || fail "could not add the Run:ai chart repository"
  helm repo update runai-oss >>"$LOG_FILE" 2>&1 || fail "could not update the Run:ai chart repository"
  local values_cp="${STATE_DIR}/values-cp.yaml"
  cat >"$values_cp" <<'YAML'
keycloakx:
  database:
    hostname: runai-backend-postgresql
    port: 5432
    database: backend
    username: user
    existingSecret: runai-backend-gen-postgresql
    existingSecretKey: password
  extraEnv: |
    - name: KEYCLOAK_ADMIN
      value: admin
    - name: KEYCLOAK_ADMIN_PASSWORD
      valueFrom:
        secretKeyRef:
          name: runai-backend-gen-keycloakx
          key: KEYCLOAK_ADMIN_PASSWORD
YAML
  local hook_args=()
  if k -n runai-backend get secret runai-backend-gen-keycloakx >/dev/null 2>&1; then
    hook_args=(--no-hooks)
  fi
  run_live runai-backend "installing control-plane ${CHART_VERSION}" \
    helm upgrade --install runai-backend runai-oss/control-plane \
      --kube-context "$CONTEXT" --namespace runai-backend --version "$CHART_VERSION" \
      -f "$values_cp" \
      --set global.domain="$DOMAIN" \
      --set global.ingress.ingressClass=nginx \
      --set global.ingress.tlsSecretName=runai-backend-tls \
      --set global.customCA.enabled=true \
      --set global.management.user="$ADMIN_EMAIL" \
      --set-string "global.management.password=${ADMIN_PASSWORD}" \
      --set tenantsManager.config.adminUsername="$ADMIN_EMAIL" \
      --set-string "tenantsManager.config.adminPassword=${ADMIN_PASSWORD}" \
      --set global.config.kubernetesDistribution=kubernetes \
      --set nats.jetstream.maxMemory=1G \
      --set nats.resources.requests.cpu=100m \
      --set nats.resources.requests.memory=512Mi \
      --set nats.resources.limits.cpu=500m \
      --set nats.resources.limits.memory=1Gi \
      --set unleashEdge.enabled=false \
      ${hook_args[@]+"${hook_args[@]}"} \
      --server-side=true --force-conflicts \
      --timeout 20m \
    || fail "could not install the control plane" runai-backend
  fit_control_plane
  keep_laptop_schedulable
  step_end

  step_begin "Waiting for the Run:ai UI"
  wait_for 600 "waiting for ${URL}" ui check_ui || fail "the Run:ai UI did not answer" runai-backend
  wait_for 300 "waiting for control plane ${CHART_VERSION}" ui check_version || fail "the control plane version endpoint did not answer" runai-backend
  ok "$(live_status ui)"
  fit_control_plane
  step_end

  step_begin "Configuring cluster DNS"
  patch_coredns
  step_end

  step_begin "Registering the cluster"
  local token uuid info
  local attempt=0
  until token=$(cp_token); do
    attempt=$((attempt + 1))
    (( attempt >= 40 )) && fail "could not sign in to the control plane" runai-backend
    progress_write running "waiting for the control plane login (${attempt}/40)"
    sleep 5
  done
  uuid=$(curl -sk --max-time 30 -H "Authorization: Bearer $token" "$URL/api/v1/clusters" \
    | python3 -c 'import sys,json
cs=json.load(sys.stdin)
print(next((c.get("uuid","") for c in cs if c.get("name")=="runai-full"), ""))')
  if [[ -z "$uuid" ]]; then
    uuid=$(curl -sk --max-time 30 -X POST "$URL/api/v1/clusters" \
      -H "Authorization: Bearer $token" -H 'Content-Type: application/json' \
      -d '{"name":"runai-full"}' | python3 -c 'import sys,json; print(json.load(sys.stdin).get("uuid",""))')
  fi
  [[ -n "$uuid" ]] || fail "could not register cluster runai-full"
  printf '%s\n' "$uuid" >"${STATE_DIR}/cluster-uuid"
  attempt=0
  local bootstrap=""
  while [[ -z "$bootstrap" ]]; do
    info=$(curl -sk --max-time 30 -G "$URL/api/v1/clusters/${uuid}/cluster-install-info" \
      --data-urlencode "version=${CHART_VERSION}" -H "Authorization: Bearer $token" || true)
    bootstrap=$(printf '%s' "$info" | python3 -c 'import sys,json
raw=sys.stdin.read()
try:
  print(json.loads(raw, strict=False).get("bootstrapToken",""))
except Exception:
  print("")')
    if [[ -z "$bootstrap" ]]; then
      attempt=$((attempt + 1))
      (( attempt >= 30 )) && fail "could not get the cluster install token"
      if (( attempt == 8 )); then
        k -n runai-backend rollout restart deploy/runai-backend-identity-manager deploy/runai-backend-cluster-service >>"$LOG_FILE" 2>&1 || true
        k -n runai-backend rollout status deploy/runai-backend-identity-manager --timeout=180s >>"$LOG_FILE" 2>&1 || true
      fi
      token=$(cp_token || true)
      sleep 5
    fi
  done
  printf '%s\n' "$bootstrap" >"${STATE_DIR}/bootstrap-token"
  chmod 600 "${STATE_DIR}/bootstrap-token"
  ok "cluster runai-full registered"
  step_end

  step_begin "Installing the Run:ai cluster services"
  if k -n runai get runaiconfig runai >/dev/null 2>&1; then
    fit_laptop_resources
  fi
  local bootstrap uuid
  bootstrap=$(cat "${STATE_DIR}/bootstrap-token")
  uuid=$(cat "${STATE_DIR}/cluster-uuid")
  k create namespace runai-reservation --dry-run=client -o yaml | k apply -f - >>"$LOG_FILE" 2>&1 || true
  run_live runai "installing runai-cluster ${CHART_VERSION}" \
    helm upgrade --install runai-cluster runai-oss/runai-cluster \
      --kube-context "$CONTEXT" --namespace runai --version "$CHART_VERSION" \
      --set "controlPlane.url=${URL}" \
      --set "controlPlane.clientID=runai-internal.installer" \
      --set "controlPlane.bootstrapToken=${bootstrap}" \
      --set "cluster.uid=${uuid}" \
      --set "cluster.url=${URL}" \
      --set global.customCA.enabled=true \
      --set clusterConfig.global.ingress.ingressClass=nginx \
      --set runai-engine.enabled=false \
      --set kai-resource-management.enabled=true \
      --set karta.enabled=true \
      --server-side=true --force-conflicts \
      --timeout 20m \
    || fail "could not install the cluster services" runai
  keep_laptop_schedulable
  step_end

  step_begin "Fitting services to this laptop"
  fit_laptop_resources
  step_end

  step_begin "Waiting for the cluster to connect"
  wait_for 600 "waiting for Run:ai cluster pods" runai check_runai_pods || fail "cluster pods are not all running" runai
  wait_for 420 "waiting for cluster state Connected" cluster check_connected || fail "the cluster did not reach Connected" runai
  ok "cluster state Connected"
  step_end

  step_begin "Verifying login"
  python3 - "$URL" "$ADMIN_EMAIL" "$ADMIN_PASSWORD" <<'PY' || fail "username and password login failed"
import base64, hashlib, json, os, re, secrets, ssl, subprocess, sys, urllib.parse, urllib.request, http.cookiejar
url, email, password = sys.argv[1], sys.argv[2], sys.argv[3]
ctx = ssl._create_unverified_context()

def kubectl(*args):
    return subprocess.check_output(["kubectl", *args], text=True).strip()

def secret(name, key):
    raw = kubectl("get", "secret", name, "-n", "runai-backend", "-o", f"jsonpath={{.data.{key}}}")
    return base64.b64decode(raw).decode()

def request(target, data=None, headers=None):
    body = None
    hdrs = dict(headers or {})
    if isinstance(data, dict):
        body = urllib.parse.urlencode(data).encode()
        hdrs.setdefault("Content-Type", "application/x-www-form-urlencoded")
    req = urllib.request.Request(target, data=body, headers=hdrs)
    with urllib.request.urlopen(req, context=ctx, timeout=60) as resp:
        return resp.status, resp.read()

kc = url + "/auth"
admin_pw = secret("runai-backend-gen-keycloakx", "KEYCLOAK_ADMIN_PASSWORD")
_, body = request(kc + "/realms/master/protocol/openid-connect/token", {
    "grant_type": "password", "client_id": "admin-cli", "username": "admin", "password": admin_pw,
})
admin = {"Authorization": "Bearer " + json.loads(body)["access_token"]}
_, body = request(kc + "/admin/realms/runai/clients?clientId=runai-admin-ui", headers=admin)
client = json.loads(body)[0]
_, body = request(kc + "/admin/realms/runai/clients/" + client["id"] + "/client-secret", headers=admin)
client_secret = json.loads(body)["value"]
verifier = secrets.token_urlsafe(48)
challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
jar = http.cookiejar.CookieJar()
opener = urllib.request.build_opener(urllib.request.HTTPSHandler(context=ctx), urllib.request.HTTPCookieProcessor(jar))
params = urllib.parse.urlencode({
    "client_id": "runai-admin-ui", "redirect_uri": url, "response_type": "code",
    "scope": "openid", "state": "installer-check",
    "code_challenge": challenge, "code_challenge_method": "S256",
})
resp = opener.open(url + "/auth/realms/runai/protocol/openid-connect/auth?" + params, timeout=60)
page = resp.read().decode("utf-8", "replace")
if re.search(r"[\u0590-\u05FF]", page):
    raise SystemExit("login page is not in English")
if 'lang="en"' not in page:
    raise SystemExit("login page is not marked as English")
action = re.search(r'<form[^>]+action="([^"]+)"', page)
if not action:
    raise SystemExit("login form was not found")
form = urllib.parse.urlencode({"username": email, "password": password, "credentialId": ""}).encode()
req = urllib.request.Request(action.group(1).replace("&amp;", "&"), data=form, headers={"Content-Type": "application/x-www-form-urlencoded"})
logged = opener.open(req, timeout=60)
code = urllib.parse.parse_qs(urllib.parse.urlparse(logged.geturl()).query).get("code", [""])[0]
if not code:
    raise SystemExit("login did not return an authorization code")
_, body = request(kc + "/realms/runai/protocol/openid-connect/token", {
    "grant_type": "authorization_code", "code": code, "redirect_uri": url,
    "client_id": "runai-admin-ui", "client_secret": client_secret, "code_verifier": verifier,
})
if "access_token" not in json.loads(body):
    raise SystemExit("login token exchange failed")
print("login ok")
PY
  save_credentials
  step_end

  step_begin "Installing agentgateway"
  install_agentgateway
  step_end

  step_begin "Verifying the agent gateway"
  verify_agentgateway
  step_end

  step_begin "Installing kagent and Agent Substrate"
  install_kagent
  step_end

  step_begin "Verifying kagent"
  verify_kagent
  publish_component_uis
  verify_component_uis
  save_credentials
  progress_write success "Run:ai, agentgateway, kagent and Agent Substrate are ready"
  step_end

  print_credentials
  if [[ "${NO_OPEN:-}" != "1" && "$(uname)" == "Darwin" ]]; then open "$URL" >/dev/null 2>&1 || true; fi
}

do_status() {
  if ! kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
    echo "Cluster ${CLUSTER} is not installed."
    exit 1
  fi
  echo "Cluster     ${CLUSTER}"
  echo "UI          $(live_status ui)"
  echo "GPUs        $(live_status gpu)"
  echo "Control     $(live_status runai-backend)"
  echo "Services    $(live_status runai)"
  echo "Connection  $(live_status cluster)"
  if [[ -f "$CREDS_FILE" ]]; then print_credentials; fi
}

tool_version() {
  local tool="$1" version=""
  case "$tool" in
    docker) version="$(docker version --format '{{.Server.Version}}' 2>/dev/null || true)"
      [[ -n "$version" ]] || version="$(docker --version 2>/dev/null | awk '{print $3}' | tr -d ',')" ;;
    kind) version="$(kind version 2>/dev/null | awk '{print $2; exit}')" ;;
    kubectl) version="$(kubectl version --client 2>/dev/null | awk '/Client Version:/{print $3; exit}')" ;;
    helm) version="$(helm version --short 2>/dev/null | head -n 1)" ;;
  esac
  printf '%s' "${version:-found}"
}

helm_release_version() {
  local release="$1" namespace="$2" fallback="$3" version=""
  if command -v helm >/dev/null 2>&1 && [[ -f "$KUBECONFIG_FILE" ]]; then
    version="$(helm list --kubeconfig "$KUBECONFIG_FILE" -n "$namespace" -o json 2>/dev/null | python3 -c '
import json, sys
name = sys.argv[1]
try:
    rows = json.load(sys.stdin)
except Exception:
    rows = []
for row in rows:
    if row.get("name") == name:
        app = (row.get("app_version") or "").strip()
        chart = (row.get("chart") or "").strip()
        if app:
            print(app)
        elif "-" in chart:
            print(chart.rsplit("-", 1)[-1])
        break
' "$release")"
  fi
  printf '%s' "${version:-$fallback}"
}

do_check() {
  local ready=1
  report() {
    local id="$1" okv="$2" detail="$3"
    printf 'CHECK id=%s ok=%s detail=%s\n' "$id" "$okv" "$detail"
    [[ "$okv" == "1" ]] || ready=0
  }
  local t
  for t in docker kind kubectl helm; do
    if [[ "$t" == "docker" ]] && ! docker_app_present; then
      report docker 0 "missing"
    elif command -v "$t" >/dev/null 2>&1; then
      report "$t" 1 "$(tool_version "$t")"
    else
      report "$t" 0 "missing"
    fi
  done
  if command -v brew >/dev/null 2>&1; then report brew 1 "$(command -v brew)"; else report brew 0 "will be installed"; fi
  local mac_cpu_count mac_memory_gib
  mac_cpu_count="$(mac_cpus)"
  mac_memory_gib="$(mac_mem_gib)"
  if (( mac_cpu_count < MIN_CPUS )); then report cpus 0 "${mac_cpu_count} CPUs, need ${MIN_CPUS}"; else report cpus 1 "${mac_cpu_count} CPUs"; fi
  if (( mac_memory_gib < MIN_MAC_MEM_GIB )); then report memory 0 "${mac_memory_gib} GiB, need ${MIN_MAC_MEM_GIB} GiB"; else report memory 1 "${mac_memory_gib} GiB"; fi
  if docker info >/dev/null 2>&1; then
    local cpus mem
    cpus=$(docker info --format '{{.NCPU}}')
    mem=$(( $(docker info --format '{{.MemTotal}}') / 1024 / 1024 / 1024 ))
    report docker-engine 1 "Docker ${cpus} CPUs, ${mem} GiB"
  fi
  local disk
  disk=$(df -g "$HOME" | awk 'NR==2{print $4}')
  if (( disk < MIN_DISK_GIB )); then report disk 0 "${disk} GiB free, need ${MIN_DISK_GIB}"; else report disk 1 "${disk} GiB free"; fi
  local net code
  net=1
  for code_url in https://ghcr.io/v2/ https://helm.ngc.nvidia.com/ https://nvcr.io/v2/; do
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 "$code_url" || true)
    if [[ "$code" == "000" || -z "$code" ]]; then net=0; fi
  done
  if [[ "$net" == "1" ]]; then report network 1 "chart and image registries reachable"; else report network 0 "cannot reach the image registries"; fi
  if port_owner_ok 80 && port_owner_ok 443; then
    report ports 1 "ports 80 and 443 are available"
  else
    report ports 0 "port 80 or 443 is already in use"
  fi
  if command -v kind >/dev/null 2>&1 && kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
    local cluster_version=""
    cluster_version="$(kubectl --kubeconfig "$KUBECONFIG_FILE" get nodes -o jsonpath='{.items[0].status.nodeInfo.kubeletVersion}' 2>/dev/null || true)"
    report cluster 1 "${cluster_version:-Installed}"
  else
    report cluster 0 "Not installed"
  fi
  if [[ -f "$CREDS_FILE" ]] && command -v kind >/dev/null 2>&1 && kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
    report runai 1 "$(helm_release_version runai-backend runai-backend "$CHART_VERSION")"
  else
    report runai 0 "Not installed"
  fi
  if command -v kubectl >/dev/null 2>&1 && kubectl --kubeconfig "$KUBECONFIG_FILE" -n agentgateway-system get deploy agentgateway >/dev/null 2>&1; then
    report agentgateway 1 "$(helm_release_version agentgateway agentgateway-system "$AGW_VERSION")"
  else
    report agentgateway 0 "Not installed"
  fi
  if command -v kubectl >/dev/null 2>&1 && kubectl --kubeconfig "$KUBECONFIG_FILE" -n kagent get deploy kagent-controller >/dev/null 2>&1; then
    report kagent 1 "$(helm_release_version kagent kagent "$KAGENT_VERSION")"
  else
    report kagent 0 "Not installed"
  fi
  if command -v kubectl >/dev/null 2>&1 && kubectl --kubeconfig "$KUBECONFIG_FILE" -n ate-system get daemonset atelet >/dev/null 2>&1; then
    report substrate 1 "$(helm_release_version substrate ate-system "v${KAGENT_VERSION}")"
  else
    report substrate 0 "Not installed"
  fi
  printf 'READY=%s\n' "$ready"
}

do_install_tools() {
  LOG_FILE="${LOG_DIR}/tools-$(date +%Y%m%d-%H%M%S).log"
  ensure_prerequisites
  start_docker
}

do_credentials() {
  if check_ui && check_connected; then
    mkdir -p "$LOG_DIR"
    LOG_FILE="${LOG_DIR}/credentials.log"
    publish_component_uis
    save_credentials
    cat "$CREDS_FILE"
    exit 0
  fi
  exit 1
}

confirm() {
  [[ "${YES:-}" == "1" ]] && return 0
  local answer
  printf '  %s [y/N] ' "$1"
  read -r answer </dev/tty || return 1
  [[ "$answer" =~ ^[Yy]$ ]]
}

do_delete() {
  LOG_FILE="${LOG_DIR}/full-delete-$(date +%Y%m%d-%H%M%S).log"
  TOTAL_STEPS=5
  banner "removing the local Run:ai platform"
  cat <<EOF
  This will delete:
    - the kind cluster "${CLUSTER}", the Run:ai control plane and cluster services, agentgateway, kagent and Agent Substrate
    - local certificates, kubeconfig and saved login details
    - Docker Desktop and its local data
    - kind, kubectl and helm

EOF
  confirm "Delete all of it?" || { echo "  Cancelled. Nothing was deleted."; exit 0; }

  step_begin "Deleting the kind cluster"
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
    run_live kind "kind delete cluster --name ${CLUSTER}" kind delete cluster --name "$CLUSTER" --kubeconfig "$KUBECONFIG_FILE" \
      || fail "kind could not delete the cluster"
  else
    ok "cluster ${CLUSTER} does not exist"
  fi
  if kind get clusters 2>/dev/null | grep -qx "runai-local"; then
    kind delete cluster --name runai-local >>"$LOG_FILE" 2>&1 || true
    ok "removed leftover cluster runai-local"
  fi
  step_end

  step_begin "Removing local state"
  rm -rf "$STATE_DIR"
  rm -f "${HOME}/.runai-local/kubeconfig" "${HOME}/.runai-local/gui-token" "${HOME}/.runai-local/gui-port-forward.pid"
  kubectl config delete-context "$CONTEXT" >>"$LOG_FILE" 2>&1 || true
  kubectl config delete-cluster "$CONTEXT" >>"$LOG_FILE" 2>&1 || true
  kubectl config unset "users.${CONTEXT}" >>"$LOG_FILE" 2>&1 || true
  ok "removed ${STATE_DIR}"
  step_end

  step_begin "Removing chart repository entries"
  if command -v helm >/dev/null 2>&1; then
    helm repo remove runai-oss >>"$LOG_FILE" 2>&1 || true
  fi
  ok "chart repository entry removed"
  step_end

  step_begin "Removing Docker, kind, kubectl and helm"
  remove_docker_and_tools
  step_end

  progress_write success "Run:ai, agentgateway, kagent, Agent Substrate, Docker, kind, kubectl and helm were removed"
  printf '\n  Everything was removed. Logs are kept in %s\n\n' "$LOG_DIR"
}

usage() {
  sed -n '3,16p' "$0" | sed 's/^# \{0,1\}//'
}

case "${1:-install}" in
  install) do_install ;;
  check) do_check ;;
  install-tools) do_install_tools ;;
  credentials) do_credentials ;;
  demo-gateway)
    kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "Cluster ${CLUSTER} is not installed."; exit 1; }
    verify_agentgateway
    ;;
  gateway)
    LOG_FILE="${LOG_DIR}/gateway-$(date +%Y%m%d-%H%M%S).log"
    ln -sf "$LOG_FILE" "${LOG_DIR}/latest.log"
    kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "Cluster ${CLUSTER} is not installed."; exit 1; }
    install_agentgateway
    verify_agentgateway
    save_credentials
    print_credentials
    ;;
  status) do_status ;;
  delete|uninstall|remove) do_delete ;;
  -h|--help|help) usage ;;
  *) usage; exit 2 ;;
esac
