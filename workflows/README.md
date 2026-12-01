# workflows/ – workflow n8n dạng JSON (nguồn gốc = repo)

Luật (ADR-001): sửa workflow = PR → anh duyệt → deploy import. Không sửa thẳng trên prod (trừ lúc anh tự làm → export lại vào đây).
Credentials KHÔNG BAO GIỜ nằm trong JSON (n8n chỉ lưu id credential; giá trị mã hoá trong DB).

Tên file: `<slug-tieng-anh>.json` (kebab-case), 1 workflow / file.

## Xuất (export) từ n8n ra repo
```bash
docker compose exec -T n8n n8n export:workflow --all --separate --pretty --output=/tmp/wf/
docker compose cp n8n:/tmp/wf/. workflows/
# đổi tên file theo slug, xem diff, bỏ trường không cần (vd. pinData), rồi commit trên nhánh claude/...
```

## Nhập (import) từ repo vào n8n
```bash
docker compose cp workflows/<ten>.json n8n:/tmp/<ten>.json
docker compose exec -T n8n n8n import:workflow --input=/tmp/<ten>.json
```
Import giữ `id` trong JSON → ghi đè workflow cùng id. Sau import kiểm workflow có bật (active) đúng ý không.
