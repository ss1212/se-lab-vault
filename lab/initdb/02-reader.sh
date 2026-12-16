#!/bin/bash
set -euo pipefail

psql -v ON_ERROR_STOP=1 \
     -v reader_password="$LAB_READER_PASSWORD" \
     --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<'SQL'
CREATE ROLE lab_reader LOGIN PASSWORD :'reader_password';
GRANT CONNECT ON DATABASE labdb TO lab_reader;
GRANT USAGE ON SCHEMA public TO lab_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO lab_reader;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO lab_reader;
SQL
