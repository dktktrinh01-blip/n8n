#!/usr/bin/env bash
# MẪU deploy.sh (khuôn chung hạ tầng v2, D4). Chạy trên máy PROD trong thư mục repo:  ./deploy.sh vYYYY.MM.DD-N
# Kéo code bằng user deploy-* (chỉ đọc) → chỉ nhận tag nằm trên main → build → up → migrate → kiểm /up → ghi log.
# Lùi bản: ./deploy.sh <tag-truoc>  (migration không tự lùi – báo anh).
main() {
  set -Eeuo pipefail
  local tag="${1:?Dùng: ./deploy.sh vYYYY.MM.DD-N}"
  local dir log up_url
  dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
  log="$HOME/deploy-$(basename "$dir").log"
  up_url="${UP_URL:-http://127.0.0.1:8080/up}"          # đặt UP_URL theo app
  export COMPOSE_FILE="${COMPOSE_FILE:-compose.yml:compose.prod.yml}"
  cd "$dir"
  # Khoá: không cho 2 deploy cùng repo chạy song song (khoá tự nhả khi script kết thúc)
  exec 9>"/tmp/deploy-$(basename "$dir").lock"
  flock -n 9 || { echo "[$(date '+%F %T')] Đang có deploy khác của $(basename "$dir") – dừng"; exit 1; }
  exec > >(tee -a "$log") 2>&1
  say() { printf '\n[%s] %s\n' "$(date '+%F %T')" "$*"; }

  [[ "$tag" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}-[0-9]+$ ]] || { say "Tag sai dạng: $tag"; exit 1; }
  [[ -f .env || -f .env.prod ]] || { say "Thiếu .env/.env.prod"; exit 1; }

  say "Deploy $tag (đang chạy: $(git describe --tags --always 2>/dev/null))"
  git fetch --tags --prune origin
  git rev-parse -q --verify "refs/tags/$tag" >/dev/null || { say "Không có tag $tag trên Forgejo"; exit 1; }
  if ! git merge-base --is-ancestor "$tag" origin/main; then
    say "DỪNG: tag $tag KHÔNG nằm trên origin/main"; exit 1
  fi
  git -c advice.detachedHead=false checkout --quiet "$tag"

  say "Build image"
  docker compose build --pull
  say "Bật DB/redis"
  docker compose up -d --wait postgres redis
  say "Migrate"
  docker compose run --rm --no-deps -T app php artisan migrate --force
  say "Bật app"
  docker compose up -d --wait --remove-orphans
  docker compose exec -T app php artisan optimize

  say "Kiểm $up_url"
  for _ in $(seq 1 30); do curl -fsS -o /dev/null "$up_url" && { say "OK: $tag đang chạy"; exit 0; }; sleep 2; done
  say "LỖI: $up_url không trả 200 – xem 'docker compose logs app'; lùi: ./deploy.sh <tag-truoc>"; exit 2
}
main "$@"; exit
