#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")" || exit 1

MIN_DISK_KB=$((10 * 1024 * 1024))
MIN_MEM_BYTES=$((4 * 1024 * 1024 * 1024))
PG_PORT="${LAB_PG_PORT:-5432}"
VAULT_PORT=8200
failures=0

pass() { printf 'PASS  %s\n' "$1"; }
info() { printf 'INFO  %s\n' "$1"; }
warn() { printf 'WARN  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n        fix: %s\n' "$1" "$2"; failures=$((failures + 1)); }

version_at_least() {
  local have_major have_minor
  have_major="${1%%.*}"
  have_minor="${1#*.}"; have_minor="${have_minor%%.*}"
  [ "$have_major" -gt "$2" ] || { [ "$have_major" -eq "$2" ] && [ "${have_minor:-0}" -ge "$3" ]; }
}

port_in_use() { ( exec 3<>"/dev/tcp/127.0.0.1/$1" ) 2>/dev/null; }

endpoint="${1:-}"
if [ -z "$endpoint" ]; then
  echo "usage: ./preflight.sh <cloud endpoint from your handout>" >&2
  exit 2
fi
case "$endpoint" in http://*|https://*) ;; *) endpoint="https://$endpoint" ;; esac

if ! command -v docker >/dev/null 2>&1; then
  fail "docker is installed" "install Docker Desktop. On Windows, turn on WSL integration: Docker Desktop, Settings, Resources, WSL integration, enable your Linux distribution"
  echo; echo "1 check failed."; exit 1
fi

if docker info >/dev/null 2>&1; then
  pass "docker is running"
else
  fail "docker is running" "start Docker Desktop, then run this again"
  echo; echo "1 check failed."; exit 1
fi

server_version="$(docker version --format '{{.Server.Version}}' 2>/dev/null || echo 0.0)"
if version_at_least "$server_version" 20 10; then
  pass "docker version $server_version (20.10 or newer)"
else
  fail "docker version $server_version is older than 20.10" "update Docker"
fi

compose_version="$(docker compose version --short 2>/dev/null | sed 's/^v//')"
if [ -n "$compose_version" ] && version_at_least "$compose_version" 2 0; then
  pass "docker compose v$compose_version"
else
  fail "docker compose v2 is available" "install the Compose v2 plugin or update Docker"
fi

free_kb="$(df -Pk . | awk 'NR==2 {print $4}')"
if [ "${free_kb:-0}" -ge "$MIN_DISK_KB" ]; then
  pass "disk: $((free_kb / 1024 / 1024)) GB free here (10 GB needed)"
else
  fail "disk: only $((free_kb / 1024 / 1024)) GB free here (10 GB needed)" "free disk space"
fi

docker_mem="$(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0)"
if [ "$docker_mem" -ge "$MIN_MEM_BYTES" ]; then
  pass "docker memory: $((docker_mem / 1024 / 1024 / 1024)) GB (4 GB needed)"
else
  fail "docker memory: $((docker_mem / 1024 / 1024 / 1024)) GB (4 GB needed)" "Docker Desktop: Settings > Resources > Memory, set 4 GB or more"
fi

if port_in_use "$PG_PORT"; then
  if [ -n "$(docker ps -q --filter 'name=^lab-postgres$' --filter status=running)" ]; then
    pass "port $PG_PORT is used by your lab-postgres container"
  else
    fail "port $PG_PORT is in use" "stop the program that uses it, or set LAB_PG_PORT to another port before ./up.sh"
  fi
else
  pass "port $PG_PORT is free"
fi

if port_in_use "$VAULT_PORT"; then
  if [ -n "$(docker ps -q --filter 'name=^lab-vault$' --filter status=running)" ]; then
    pass "port $VAULT_PORT is used by your lab-vault container"
  else
    fail "port $VAULT_PORT is in use" "stop the program that uses it (for example a Vault you started by hand)"
  fi
else
  pass "port $VAULT_PORT is free"
fi

if grep -qi microsoft /proc/version 2>/dev/null; then
  pass "running inside WSL"
  case "$PWD" in
    /mnt/*) fail "this folder is on the Windows drive ($PWD)" "copy the repo into your Linux home. Run: cp -r \"$(dirname "$PWD")\" ~/ && cd ~/$(basename "$(dirname "$PWD")")/lab && chmod +x *.sh initdb/*.sh && sed -i 's/\r$//' *.sh initdb/*.sh   then run ./preflight.sh again from there" ;;
    *)      pass "folder is on the Linux disk" ;;
  esac
fi

if grep -lq $'\r' ./*.sh 2>/dev/null; then
  fail "script files have Windows line endings" "run: sed -i 's/\\r\$//' *.sh initdb/*.sh"
fi

case "$(uname -m)" in
  arm64|aarch64) info "architecture arm64: the executor runs under emulation and is slower. This is normal" ;;
  x86_64|amd64)  pass "architecture amd64" ;;
  *)             warn "architecture $(uname -m) is not tested" ;;
esac

command -v curl >/dev/null 2>&1 || { echo "FAIL  curl is not installed"; exit 1; }
http_code="$(curl -sS -o /dev/null -m 15 -w '%{http_code}' "$endpoint" 2>/dev/null || true)"
if [ -n "$http_code" ] && [ "$http_code" != "000" ]; then
  pass "controller reachable: $endpoint (HTTP $http_code)"
else
  fail "controller not reachable: $endpoint" "check VPN or proxy. See the proxy flags below"
fi

proxy="${HTTPS_PROXY:-${https_proxy:-}}"
if [ -n "$proxy" ]; then
  info "proxy detected. Add to ./run.sh:  --https-proxy $proxy"
  info "if your proxy re-signs TLS (for example Zscaler), also add:  --ca-bundle <your corporate root CA file>"
fi

for image in postgres:16 hashicorp/vault:1.17 alpine:3.20; do
  if docker pull -q "$image" >/dev/null 2>&1; then
    pass "docker can pull $image"
  else
    fail "docker cannot pull $image" "check network, VPN, proxy or Docker Hub login. Docker Desktop: Settings > Resources > Proxies"
  fi
done

if docker run --rm alpine:3.20 getent hosts host.docker.internal >/dev/null 2>&1; then
  pass "containers can resolve host.docker.internal"
elif [ "$(uname -s)" = "Linux" ]; then
  warn "containers cannot resolve host.docker.internal. Common on Linux. Tell your facilitator"
else
  fail "containers can resolve host.docker.internal" "update Docker Desktop. If it persists, tell your facilitator"
fi

echo
if [ "$failures" -eq 0 ]; then
  echo "All checks passed."
else
  echo "$failures check(s) failed."
  exit 1
fi
