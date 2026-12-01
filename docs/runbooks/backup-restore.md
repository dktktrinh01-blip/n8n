# Backup / khôi phục Postgres stack n8n

## Backup
- Script: `scripts/backup-n8n.sh` (chạy trong `/srv/n8n`). `pg_dump -Fc` RIÊNG DB `n8n` và `secretary`, kèm `.sha256`.
- Local: `/srv/backups/n8n` giữ 7 bản/DB. Synology: `/mnt/apps-data/backup/n8n` (nếu `/mnt/apps-data` đang mount) giữ 30 bản/DB.
- Biến chỉnh: `BACKUP_DIR`, `NAS_MOUNT`, `NAS_DIR`, `KEEP`, `NAS_KEEP`, `DBS`.
- Lên lịch (phiên hạ tầng làm trên VM 230): systemd timer / cron hằng đêm gọi `/srv/n8n/scripts/backup-n8n.sh`.
- **Dump không chứa `N8N_ENCRYPTION_KEY`** – khoá phải lưu dự phòng riêng (vị trí ghi trong DICH-VU.md). Mất khoá = credentials không giải mã được.

## Khôi phục thử DB `secretary` vào DB tạm (không đụng DB thật)
```bash
cd /srv/n8n                                   # dev: /data/projects/n8n
f=/srv/backups/n8n/secretary-YYYYMMDD-HHMMSS.dump
(cd "$(dirname "$f")" && sha256sum -c "$(basename "$f").sha256")
docker compose exec -T postgres createdb -U postgres -O secretary_app secretary_restore_test
docker compose exec -T postgres pg_restore -U postgres -d secretary_restore_test --exit-on-error < "$f"
docker compose exec -T postgres psql -U postgres -d secretary_restore_test -c '\dt *.*' -c 'select count(*) from <bang>'
docker compose exec -T postgres dropdb -U postgres secretary_restore_test   # xong thì xoá DB tạm
```
Roles (`secretary_app`, `secretary_ro`) là đối tượng toàn cụm, không nằm trong dump DB → khôi phục sang cụm MỚI thì cụm đó phải tạo roles trước
(volume mới: `postgres/init/10-roles-and-databases.sh` tự tạo), nếu không dùng `--no-owner --no-privileges`.

## Khôi phục thật (thay DB đang chạy) – báo anh trước (D10: DROP DB = không đảo ngược)
1. Backup ngay bản hiện tại (`scripts/backup-n8n.sh`).
2. `n8n`: `docker compose stop n8n`; `secretary`: dừng Tools Hub module Thư ký.
3. `dropdb` + `createdb -O <chu>` + `pg_restore` như trên vào đúng tên DB.
4. `docker compose up -d --wait`; kiểm `curl -fsS http://127.0.0.1:8083/healthz`.
