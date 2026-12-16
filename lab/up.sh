#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

STATE=.lab-state
CONTAINER=lab-postgres

die() { echo "ERROR: $*" >&2; exit 1; }

random_hex() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 12
  else
    LC_ALL=C tr -dc 'a-f0-9' </dev/urandom | head -c 24 || true
  fi
}

state_value() { grep "^$1=" "$STATE" | head -n1 | cut -d= -f2-; }

student_id="${1:-}"
[ -n "$student_id" ] || die "usage: ./up.sh <student id>   example: ./up.sh s07"
[[ "$student_id" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] \
  || die "student id must use lowercase letters, digits and hyphens: '$student_id'"

command -v docker >/dev/null 2>&1 || die "docker is not installed"
docker info >/dev/null 2>&1 || die "docker is not running. Start Docker, then retry"
docker compose version >/dev/null 2>&1 || die "docker compose v2 is missing"

if [ -f "$STATE" ]; then
  existing_id="$(state_value LAB_STUDENT_ID)"
  [ "$existing_id" = "$student_id" ] \
    || die "this folder is set up for '$existing_id'. Run ./down.sh first"
else
  if [ -n "$(docker ps -aq --filter "name=^${CONTAINER}$")" ] \
     || docker volume inspect lab-pgdata >/dev/null 2>&1; then
    die "an old $CONTAINER container or lab-pgdata volume exists without its saved password. Run ./down.sh first"
  fi
  (
    umask 077
    {
      echo "LAB_STUDENT_ID=$student_id"
      echo "LAB_PG_PORT=${LAB_PG_PORT:-5432}"
      echo "LAB_ADMIN_PASSWORD=$(random_hex)"
      echo "LAB_VAULT_ROOT_TOKEN=root-$(random_hex)"
      echo "LAB_READER_PASSWORD=$(random_hex)"
    } >"$STATE"
  )
fi

if ! grep -q '^LAB_VAULT_ROOT_TOKEN=' "$STATE"; then
  echo "LAB_VAULT_ROOT_TOKEN=root-$(random_hex)" >>"$STATE"
fi

port="$(state_value LAB_PG_PORT)"
if [ -z "$(docker ps -q --filter "name=^${CONTAINER}$" --filter status=running)" ] \
   && ( exec 3<>"/dev/tcp/127.0.0.1/$port" ) 2>/dev/null; then
  die "port $port is in use by another program. Stop it, or run ./down.sh and then LAB_PG_PORT=<free port> ./up.sh $student_id"
fi
if [ -z "$(docker ps -q --filter 'name=^lab-vault$' --filter status=running)" ] \
   && ( exec 3<>"/dev/tcp/127.0.0.1/8200" ) 2>/dev/null; then
  die "port 8200 is in use by another program. Stop it, then run ./up.sh $student_id again"
fi
reader_password="$(state_value LAB_READER_PASSWORD)"
[ -n "$reader_password" ] || die "saved password is empty. Run ./down.sh, then ./up.sh again"

docker compose --env-file "$STATE" up -d

echo "Waiting for Postgres to be ready..."
for _ in $(seq 1 60); do
  health="$(docker inspect --format '{{.State.Health.Status}}' "$CONTAINER" 2>/dev/null || echo missing)"
  [ "$health" = "healthy" ] && break
  sleep 3
done
[ "${health:-}" = "healthy" ] || die "Postgres did not become healthy. Run: docker logs $CONTAINER"

echo "Waiting for Vault to be ready..."
vault_health=""
for _ in $(seq 1 30); do
  vault_health="$(docker inspect --format '{{.State.Health.Status}}' lab-vault 2>/dev/null || echo missing)"
  [ "$vault_health" = "healthy" ] && break
  sleep 2
done
[ "$vault_health" = "healthy" ] || die "Vault did not become healthy. Run: docker logs lab-vault"

rows=""
for _ in 1 2 3 4 5; do
  rows="$(docker exec -e PGPASSWORD="$reader_password" "$CONTAINER" \
    psql -h 127.0.0.1 -U lab_reader -d labdb -tAc 'select count(*) from customers' 2>/dev/null || true)"
  [ "$rows" = "6" ] && break
  sleep 2
done
[ "$rows" = "6" ] || die "lab_reader could not read labdb.customers. Run ./down.sh, then ./up.sh again"

cat <<EOF

Postgres and Vault are ready.

Postgres host:port           host.docker.internal:${port}
Postgres database / user     labdb / lab_reader
Postgres password            ${reader_password}

Copy these three lines to a text file.
Vault (dev mode) runs in the container lab-vault.
Next: ./vault-setup.sh ${student_id}
EOF
