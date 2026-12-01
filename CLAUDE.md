# n8n – CLAUDE.md (tầng 1, ≤80 dòng)

Quy tắc chung: xem `assistant/memory/CLAUDE.md` (bản gốc, tầng 0); dưới đây chỉ là phần riêng của dự án.

## App là gì
- n8n prod của anh: lịch, Google Chat, Google Workspace, hàm `data.get/post` gọi Data API; workflow JSON trong `workflows/`.

## Nơi chạy
- Dev: VM 220 `/data/projects/n8n` – https://dev-lab.tail57f8f9.ts.net:8448 (`dev-switch n8n`).
- Prod: VM 230 `/srv/n8n` – https://apps-prod.tail57f8f9.ts.net:8448 (← 127.0.0.1:8083). Deploy: tag `v*` → `deploy.sh` (skill `release`).

## Stack
- n8n (image ghim phiên bản) + Postgres (DB `n8n`, thêm DB `secretary` cho thư ký – user riêng). Compose project `n8n`; service `n8n`, `postgres` (thợ dựng chỉnh lại mục này + lệnh dưới).

## Lệnh hay dùng (dev)
```bash
docker compose up -d --wait            # bật (hoặc dev-switch n8n)
docker compose logs -f n8n
```

## Ngoại lệ so với tầng 0
- không có.

## Tài liệu (tầng 3 – đọc khi cần)
- Tổng quan: `docs/overview/` · Quyết định: `docs/decisions/` · Runbook: `docs/runbooks/` · Nhật ký: `docs/journal/YYYY-MM.md`.

## Status (5 mục gần nhất – cũ chuyển `docs/archive/status.md`)
- 2026-12-01 – tạo repo từ `infra/conventions/template/` (phiên hạ tầng, lô tổng quản) – khung trống, chờ thợ dựng
