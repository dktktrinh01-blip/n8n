#!/usr/bin/env bash
# Backup Postgres stack n8n: pg_dump -Fc RIÊNG từng DB (n8n, secretary) + sha256.
# Giữ KEEP bản/DB ở BACKUP_DIR; chép sang NAS_DIR (Synology) nếu NAS_MOUNT đang mount (hoặc NAS_DIR đã có sẵn).
# Chạy trong thư mục repo (prod: /srv/n8n), ví dụ timer hằng đêm:  /srv/n8n/scripts/backup-n8n.sh
# Thử trên dev:  BACKUP_DIR=/tmp/n8n-bk NAS_DIR=/tmp/n8n-nas scripts/backup-n8n.sh
# LƯU Ý: dump KHÔNG chứa N8N_ENCRYPTION_KEY – khoá này phải lưu dự phòng riêng (DICH-VU.md), thiếu khoá = credentials vô dụng.
# Khôi phục: docs/runbooks/backup-restore.md
set -Eeuo pipefail
BACKUP_DIR="${BACKUP_DIR:-/srv/backups/n8n}"
NAS_MOUNT="${NAS_MOUNT:-/mnt/apps-data}"
NAS_DIR="${NAS_DIR:-$NAS_MOUNT/backup/n8n}"
KEEP="${KEEP:-7}"
NAS_KEEP="${NAS_KEEP:-30}"
DBS=(${DBS:-n8n secretary})

dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
cd "$dir"
say() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }
umask 077
mkdir -p "$BACKUP_DIR"
stamp="$(date +%Y%m%d-%H%M%S)"

prune() {  # prune <thư mục> <db> <số bản giữ>
  local d="$1" db="$2" keep="$3" f
  ls -1t "$d/$db"-*.dump 2>/dev/null | tail -n +"$((keep + 1))" | while read -r f; do
    rm -f -- "$f" "$f.sha256"; say "Xoá bản cũ: $f"
  done
}

nas_ok=0
if mountpoint -q "$NAS_MOUNT" 2>/dev/null || [[ -d "$NAS_DIR" ]]; then mkdir -p "$NAS_DIR" && nas_ok=1; fi

for db in "${DBS[@]}"; do
  f="$BACKUP_DIR/$db-$stamp.dump"
  docker compose exec -T postgres pg_dump -U postgres -Fc -d "$db" > "$f.part"
  mv "$f.part" "$f"
  (cd "$BACKUP_DIR" && sha256sum "$(basename "$f")" > "$(basename "$f").sha256")
  say "OK $db → $f ($(du -h "$f" | cut -f1))"
  # Kiểm nhanh: file đọc được bằng pg_restore
  docker compose exec -T postgres pg_restore -l < "$f" >/dev/null
  prune "$BACKUP_DIR" "$db" "$KEEP"
  if (( nas_ok )); then
    cp --preserve=timestamps "$f" "$f.sha256" "$NAS_DIR/"   # NFS Synology: không giữ được chủ sở hữu
    (cd "$NAS_DIR" && sha256sum -c --quiet "$(basename "$f").sha256")
    say "Chép NAS: $NAS_DIR/$(basename "$f")"
    prune "$NAS_DIR" "$db" "$NAS_KEEP"
  fi
done
(( nas_ok )) || say "CẢNH BÁO: $NAS_MOUNT chưa mount – chỉ có bản local ở $BACKUP_DIR"
