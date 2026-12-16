#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

STATE=.lab-state
VAULT_CONTAINER=lab-vault

die() { echo "ERROR: $*" >&2; exit 1; }
state_value() { grep "^$1=" "$STATE" | head -n1 | cut -d= -f2-; }
run_vault() {
  local token="$1"; shift
  docker exec -i -e VAULT_ADDR=http://127.0.0.1:8200 -e VAULT_TOKEN="$token" "$VAULT_CONTAINER" vault "$@"
}

student_id="${1:-}"
[ -n "$student_id" ] || die "usage: ./vault-setup.sh <student id>   example: ./vault-setup.sh s07"
[ -f "$STATE" ] || die "Postgres is not set up. Run ./up.sh $student_id first"
[ "$(state_value LAB_STUDENT_ID)" = "$student_id" ] \
  || die "this folder is set up for '$(state_value LAB_STUDENT_ID)', not '$student_id'"

command -v docker >/dev/null 2>&1 || die "docker is not installed"
[ -n "$(docker ps -q --filter "name=^${VAULT_CONTAINER}$" --filter status=running)" ] \
  || die "the Vault container is not running. Run ./up.sh $student_id first"
root_token="$(state_value LAB_VAULT_ROOT_TOKEN)"
[ -n "$root_token" ] || die "no Vault root token saved. Run ./down.sh, then ./up.sh $student_id"
run_vault "$root_token" token lookup >/dev/null 2>&1 || die "Vault rejected the saved root token. Run ./down.sh, then ./up.sh $student_id"

password="$(state_value LAB_READER_PASSWORD)"
[ -n "$password" ] || die "saved Postgres password is empty. Run ./down.sh, then ./up.sh $student_id"

run_vault "$root_token" kv put "secret/lab/${student_id}/db" username=lab_reader password="$password" >/dev/null
echo "Secret written: secret/lab/${student_id}/db"

run_vault "$root_token" policy write lab-read - >/dev/null <<POLICY
path "secret/data/lab/${student_id}/*" {
  capabilities = ["read"]
}
POLICY
echo "Policy written: lab-read (read only on secret/data/lab/${student_id}/*)"

token="$(run_vault "$root_token" token create -policy=lab-read -ttl=720h -field=token)"
[ -n "$token" ] || die "could not create the token"

if [ "$(run_vault "$token" kv get -field=username "secret/lab/${student_id}/db" 2>/dev/null || true)" != "lab_reader" ]; then
  die "the new token cannot read secret/lab/${student_id}/db"
fi
probe="secret/lab/not-${student_id}/probe"
run_vault "$root_token" kv put "$probe" probe=1 >/dev/null
leaked=no
run_vault "$token" kv get "$probe" >/dev/null 2>&1 && leaked=yes
run_vault "$root_token" kv metadata delete "$probe" >/dev/null 2>&1 || true
[ "$leaked" = no ] || die "the new token can read other paths. It must not"

cat <<EOF

Vault is ready.

Vault URL (Admin UI form)       http://host.docker.internal:8200
Vault token (read only)         ${token}
Secret path                     lab/${student_id}/db
Key                             password

Copy these four lines to your text file. Never give the executor the root token.
EOF
