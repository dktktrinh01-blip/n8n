# ADR-001 – Stack n8n: n8n + Postgres chung DB `n8n` và `secretary`

- Ngày: 2026-12-01
- Trạng thái: Đã chốt
- Người quyết định: anh (chốt 30/11 15:15 và 01/12 11:29); thợ Code VM 220 ghi
- Nguồn: `drafts` `apps/n8n/2026-11-30-n8n-apps-prod.md` (+ bổ sung 01/12), `assistant/secretary/2026-12-01-system-allocation.md` (mục "Anh chốt (11:29)")

## Bối cảnh
Trợ lý thư ký cần n8n làm "tay chân" (Google Workspace, cron, workflow cho Claude gọi). Dữ liệu thư ký cần một Postgres;
anh chốt dùng chung máy Postgres của n8n, mỗi DB một user riêng, Tools Hub (module Thư ký) nối qua mạng nội bộ VM 230.

## Phương án đã cân nhắc
1. Postgres thư ký tách riêng (stack `/srv/secretary`) – bị thay bởi chốt 11:29 (thêm RAM, thêm 1 thứ phải backup).
2. **Chung Postgres với n8n, tách DB + user** – chọn.
3. n8n dùng SQLite mặc định – bỏ: khó backup nhất quán, không hợp chạy dài.

## Quyết định
- Compose project `n8n`: service `n8n` (`n8nio/n8n` GHIM bản – 2.49.9 = `stable` lúc 01/12/2026) + `postgres` (`postgres:17-alpine`, giống Tools Hub).
- Cổng chỉ 127.0.0.1: dev `8048`, prod `8083` → 5678; tailnet `:8448` qua `tailscale serve`. Postgres không publish cổng.
- Postgres thêm vào network ngoài `secretary-db` (tên cố định, `--internal`), alias `pg-n8n` → Tools Hub prod nối `pg-n8n:5432` DB `secretary`.
- Roles (tạo bằng `postgres/init/10-roles-and-databases.sh` khi volume mới):
  - `postgres` superuser – chỉ quản trị/backup; `n8n` – chủ DB `n8n`; `secretary_app` – chủ DB `secretary`;
  - `secretary_ro` – chỉ CONNECT + SELECT `secretary` (cả bảng/schema `secretary_app` tạo sau, qua ALTER DEFAULT PRIVILEGES), phiên mặc định read-only;
  - REVOKE CONNECT của PUBLIC trên `n8n`, `secretary`, `postgres` → `n8n` không vào được `secretary` và ngược lại.
- `N8N_ENCRYPTION_KEY` + mật khẩu trong `.env` (không commit). Tắt diagnostics/telemetry, thông báo phiên bản, personalization.
- Backup: `scripts/backup-n8n.sh` – `pg_dump -Fc` riêng từng DB, 7 bản local `/srv/backups/n8n`, chép Synology `/mnt/apps-data/backup/n8n`, sha256.
- Workflow JSON trong `workflows/`; sửa qua PR. Deploy: tag `v*` → `deploy.sh` (pull image ghim, tạo `secretary-db` nếu thiếu, kiểm `/healthz`).

## Lý do
Một Postgres ít RAM hơn, một chỗ backup; tách DB + user + REVOKE PUBLIC đủ cách ly giữa n8n và dữ liệu thư ký.
Network `--internal` riêng chỉ cho DB: Tools Hub thấy Postgres mà không thấy n8n, không ra tailnet.

## Hệ quả
- Script init chỉ chạy khi volume mới; đổi mật khẩu/role sau này phải làm bằng `psql` tay (ghi runbook).
- Stack Tools Hub prod phải khai báo `secretary-db` là network external.
- Nâng n8n = PR đổi tag image; n8n tự migrate DB khi khởi động → backup trước khi nâng.
- Dump không chứa `N8N_ENCRYPTION_KEY` → khoá lưu dự phòng riêng.
