#!/bin/sh
set -eu

psql --set=ON_ERROR_STOP=1 --username="$POSTGRES_USER" --dbname=postgres <<'SQL'
\getenv n8n_password N8N_DB_PASSWORD
\getenv gateway_password KOTOGATEWAY_DB_PASSWORD

CREATE ROLE n8n LOGIN PASSWORD :'n8n_password';
CREATE ROLE kotogateway LOGIN PASSWORD :'gateway_password';

CREATE DATABASE n8n OWNER n8n;
CREATE DATABASE kotogateway OWNER kotogateway;

REVOKE ALL ON DATABASE n8n FROM PUBLIC;
REVOKE ALL ON DATABASE kotogateway FROM PUBLIC;
SQL
