# n8n – CLAUDE.md (tầng 1, ≤80 dòng)

Quy tắc chung: xem `assistant/memory/CLAUDE.md` (bản gốc, tầng 0); dưới đây chỉ là phần riêng của dự án.

## App là gì
- n8n prod của anh: lịch, Google Chat, Google Workspace, hàm `data.get/post` gọi Data API; workflow JSON trong `workflows/`.

## Nơi chạy
- Dev: VM 220 `/data/projects/n8n` – https://dev-lab.tail57f8f9.ts.net:8448 (`dev-switch n8n`).
- Prod: VM 230 `/srv/n8n` – https://apps-prod.tail57f8f9.ts.net:8448 (← 127.0.0.1:8083). Deploy: tag `v*` → `deploy.sh` (skill `release`).

## Stack (ADR-001)
- Compose project `n8n`: `n8n` (`n8nio/n8n:2.49.9` ghim) + `postgres` (`postgres:17-alpine`, không publish cổng).
- Cổng: dev `127.0.0.1:8048`, prod `127.0.0.1:8083` → 5678; tailnet `:8448`. Network ngoài `secretary-db` (internal, alias `pg-n8n`) cho Tools Hub.
- DB `n8n` (user `n8n`), DB `secretary` (chủ `secretary_app`, chỉ đọc `secretary_ro`); tạo bằng `postgres/init/` khi volume mới.
- Bí mật: `.env` (mẫu `.env.example`). Backup: `scripts/backup-n8n.sh` (runbook `docs/runbooks/backup-restore.md`).
- Workflow JSON: `workflows/` (import/export/publish + credential xem `workflows/README.md`). Data API: network ngoài `apps-api` (ADR-002).

## Lệnh hay dùng (dev)
```bash
docker network create --internal secretary-db   # 1 lần / máy (deploy.sh tự làm ở prod)
dev-switch n8n                                  # hoặc: docker compose up -d --wait
curl -fsS http://127.0.0.1:8048/healthz
docker compose logs -f n8n
docker compose exec postgres psql -U postgres -d secretary
BACKUP_DIR=/tmp/n8n-bk NAS_DIR=/tmp/n8n-nas scripts/backup-n8n.sh
```

## Ngoại lệ so với tầng 0
- không có.

## Tài liệu (tầng 3 – đọc khi cần)
- Tổng quan: `docs/overview/` · Quyết định: `docs/decisions/` · Runbook: `docs/runbooks/` · Nhật ký: `docs/journal/YYYY-MM.md`.

## Status (5 mục gần nhất – cũ chuyển `docs/archive/status.md`)
- 2026-12-01 – `by` = email người bấm: `data.post` tự điền email Chủ từ node Set "Cấu hình" (`owner_email`; KHÔNG mở `$env`), MCP `xac_nhan_viec` thêm `nguoi_bam`, ADR-003; thử dev: body có `by` đúng, 422 khi by sai – nhánh `claude/20261201-by-owner` (PR #4). Prod: import/publish lại sau deploy
- 2026-12-01 – hàm chung `data.get`/`data.post` + MCP `/mcp/thu-ky` (5 tool), n8n join `apps-api`, ADR-002; thử dev: import/publish OK, gọi tools-hub dev ra 401 đúng (token giả) – nhánh `claude/20261201-secretary-subworkflows`. Chờ: token thật, pha Google (mục 2–5, 7)
- 2026-12-01 – dựng stack n8n + Postgres (DB n8n, secretary), deploy.sh, backup, ADR-001; đã thử trên VM 220 (thợ Code, PR nhánh `claude/20261201-n8n-stack`)
- 2026-12-01 – tạo repo từ `infra/conventions/template/` (phiên hạ tầng, lô tổng quản) – khung trống, chờ thợ dựng
