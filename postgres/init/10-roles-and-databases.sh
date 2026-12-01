#!/usr/bin/env bash
# Chạy MỘT LẦN khi volume Postgres mới (docker-entrypoint-initdb.d). Mật khẩu lấy từ biến môi trường (.env).
# Kết quả (ADR-001):
#   - user n8n          : chủ DB n8n; không CONNECT được DB secretary/postgres
#   - user secretary_app: chủ DB secretary; không CONNECT được DB n8n/postgres
#   - user secretary_ro : chỉ CONNECT + SELECT DB secretary (cả bảng secretary_app tạo sau), phiên mặc định read-only
set -Eeuo pipefail
: "${N8N_DB_PASSWORD:?}" "${SECRETARY_APP_PASSWORD:?}" "${SECRETARY_RO_PASSWORD:?}"

psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d postgres \
  -v n8n_pw="$N8N_DB_PASSWORD" -v app_pw="$SECRETARY_APP_PASSWORD" -v ro_pw="$SECRETARY_RO_PASSWORD" <<'SQL'
-- Không ai ngoài superuser vào DB quản trị
REVOKE CONNECT ON DATABASE postgres FROM PUBLIC;

-- DB n8n
CREATE ROLE n8n LOGIN PASSWORD :'n8n_pw';
CREATE DATABASE n8n OWNER n8n;
REVOKE CONNECT, TEMPORARY ON DATABASE n8n FROM PUBLIC;

-- DB secretary
CREATE ROLE secretary_app LOGIN PASSWORD :'app_pw';
CREATE ROLE secretary_ro LOGIN PASSWORD :'ro_pw';
ALTER ROLE secretary_ro SET default_transaction_read_only = on;
CREATE DATABASE secretary OWNER secretary_app;
REVOKE CONNECT, TEMPORARY ON DATABASE secretary FROM PUBLIC;
GRANT CONNECT ON DATABASE secretary TO secretary_ro;

\connect secretary
-- PG17: schema public thuộc pg_database_owner (= secretary_app); PUBLIC không có CREATE
GRANT USAGE ON SCHEMA public TO secretary_ro;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO secretary_ro;
-- Bảng / schema secretary_app tạo SAU này: secretary_ro tự có SELECT / USAGE
ALTER DEFAULT PRIVILEGES FOR ROLE secretary_app GRANT SELECT ON TABLES TO secretary_ro;
ALTER DEFAULT PRIVILEGES FOR ROLE secretary_app GRANT USAGE ON SCHEMAS TO secretary_ro;
SQL
echo "init: đã tạo user n8n, secretary_app, secretary_ro và DB n8n, secretary"
