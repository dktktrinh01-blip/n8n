#!/usr/bin/env bash
# deploy.sh n8n (khuôn chung hạ tầng v2, D4). Chạy trên VM 230 trong /srv/n8n:  ./deploy.sh vYYYY.MM.DD-N
# Kéo code bằng user deploy-* (chỉ đọc) → chỉ nhận tag nằm trên main → tạo network secretary-db + apps-api → pull image ghim → up → kiểm /healthz → ghi log.
# Lùi bản: ./deploy.sh <tag-truoc>  (n8n tự migrate DB khi khởi động – lùi bản lớn có thể cần khôi phục backup, báo anh).
main() {
  set -Eeuo pipefail
  local tag="${1:?Dùng: ./deploy.sh vYYYY.MM.DD-N}"
  local dir log up_url
  dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
  log="$HOME/deploy-$(basename "$dir").log"
  up_url="${UP_URL:-http://127.0.0.1:8083/healthz}"
  export COMPOSE_FILE="${COMPOSE_FILE:-compose.yml:compose.prod.yml}"
  cd "$dir"
  # Khoá: không cho 2 deploy cùng repo chạy song song (khoá tự nhả khi script kết thúc)
  exec 9>"/tmp/deploy-$(basename "$dir").lock"
  flock -n 9 || { echo "[$(date '+%F %T')] Đang có deploy khác của $(basename "$dir") – dừng"; exit 1; }
  exec > >(tee -a "$log") 2>&1
  say() { printf '\n[%s] %s\n' "$(date '+%F %T')" "$*"; }

  [[ "$tag" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}-[0-9]+$ ]] || { say "Tag sai dạng: $tag"; exit 1; }
  [[ -f .env ]] || { say "Thiếu .env (xem .env.example)"; exit 1; }

  say "Deploy $tag (đang chạy: $(git describe --tags --always 2>/dev/null))"
  git fetch --tags --prune origin
  git rev-parse -q --verify "refs/tags/$tag" >/dev/null || { say "Không có tag $tag trên Forgejo"; exit 1; }
  if ! git merge-base --is-ancestor "$tag" origin/main; then
    say "DỪNG: tag $tag KHÔNG nằm trên origin/main"; exit 1
  fi
  git -c advice.detachedHead=false checkout --quiet "$tag"

  if ! docker network inspect secretary-db >/dev/null 2>&1; then
    say "Tạo network secretary-db (internal)"
    docker network create --internal secretary-db >/dev/null
  fi
  if ! docker network inspect apps-api >/dev/null 2>&1; then
    say "Tạo network apps-api (n8n gọi Data API clinic-admin / tools-hub)"
    docker network create apps-api >/dev/null
  fi

  say "Kéo image (bản ghim trong compose.yml)"
  docker compose pull --quiet
  say "Bật postgres + n8n"
  docker compose up -d --wait --remove-orphans

  say "Kiểm $up_url"
  for _ in $(seq 1 30); do curl -fsS -o /dev/null "$up_url" && { say "OK: $tag đang chạy"; exit 0; }; sleep 2; done
  say "LỖI: $up_url không trả 200 – xem 'docker compose logs n8n'; lùi: ./deploy.sh <tag-truoc>"; exit 2
}
main "$@"; exit
