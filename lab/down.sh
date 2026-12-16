#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

STATE=.lab-state

command -v docker >/dev/null 2>&1 || { echo "ERROR: docker is not installed" >&2; exit 1; }
docker info >/dev/null 2>&1 || { echo "ERROR: docker is not running. Start Docker, then retry" >&2; exit 1; }

if [ -f "$STATE" ]; then
  LAB_VAULT_ROOT_TOKEN=unused docker compose --env-file "$STATE" down -v
else
  LAB_ADMIN_PASSWORD=unused LAB_READER_PASSWORD=unused LAB_VAULT_ROOT_TOKEN=unused docker compose down -v
fi

rm -f "$STATE"
echo "Lab Postgres and Vault removed."
