# workflows/ – workflow n8n dạng JSON (nguồn gốc = repo)

Luật (ADR-001): sửa workflow = PR → anh duyệt → deploy import. Không sửa thẳng trên prod (trừ lúc anh tự làm → export lại vào đây).
Credentials KHÔNG BAO GIỜ nằm trong JSON: JSON chỉ trỏ tới **id/tên cố định** của credential; giá trị token nhập trong n8n (mã hoá trong DB).

Tên file: `<slug-tieng-anh>.json` (kebab-case), 1 workflow / file. Id workflow cố định (16 ký tự) để workflow khác gọi theo id.

## Danh sách (ADR-002)
| File | Id | Tên | Việc |
|---|---|---|---|
| `secretary-data-get.json` | `secDataGet000001` | `data.get` | Hàm chung đọc Data API: `data.get(nguon, tai_nguyen, tham_so[, ben_goi])` |
| `secretary-data-post.json` | `secDataPost00001` | `data.post` | Hàm chung ghi Data API (chỉ lệnh trong danh sách trắng): `data.post(nguon, lenh, du_lieu[, ben_goi])` |
| `secretary-mcp-server.json` | `secMcpServer0001` | `mcp.thu-ky` | MCP Server Trigger `/mcp/thu-ky` cho thư ký Claude – 5 tool bọc 2 hàm trên |
| `credentials.template.json` | – | – | **Khung** 3 credential (id + tên cố định, giá trị `DOI-TOKEN-THAT`) – không phải bí mật |

### Hàm `data.get` / `data.post`
- `nguon` ∈ `clinic-admin` → `http://clinic-admin-app:8080/api/data/v1`, `tools-hub` → `http://tools-hub-app:8080/api/data/v1`
  (mạng Docker ngoài `apps-api`; n8n join trong `compose.prod.yml` / `compose.override.yml`).
- Danh sách trắng theo `infra/conventions/DATA-API.md` (node Code "Kiểm danh sách trắng" – thêm nguồn/tài nguyên/lệnh = thêm 1 dòng ở đó + cập nhật DATA-API.md):
  - đọc: clinic-admin `tasks`, `documents`, `recipients` · tools-hub `tasks`, `schedule`, `availability`, `settings` (+ tham số được phép từng tài nguyên).
  - ghi: clinic-admin `tasks.ack|done|snooze` · tools-hub `tasks.create|ack|done|snooze` (+ trường được phép). `summaries` (chỉ clinic-manager đẩy) KHÔNG có.
  - trường `by` = **email người bấm** (ADR-003). clinic-admin BẮT BUỘC và chỉ nhận người nhận / người giao / Chủ (thiếu → 422, khác → 403 `not_assignee`).
    `tasks.ack|done|snooze` (clinic-admin + tools-hub) thiếu `by` → `data.post` tự điền email Chủ từ biến môi trường `SECRETARY_OWNER_EMAIL`
    (compose → `.env`); chưa đặt biến → 422 cục bộ. clinic-admin: `by` không phải email → 422 cục bộ.
- Trả về: `{ ok, http, nguon, tai_nguyen|lenh, data, meta, loi, chi_tiet, nhat_ky: { luc, ms, ben_goi, url } }`.
  401 = token sai/thu hồi · 403 = thiếu scope · 404/409/422 = lỗi từ API (kèm `chi_tiet.message/errors`) ·
  422 cục bộ = bị chặn bởi danh sách trắng (không gọi API) · `http: 0` = không nối được.
- Nhật ký gọi = execution của n8n (lưu mọi execution thành công/lỗi, 14 ngày – `EXECUTIONS_DATA_MAX_AGE`). Token không có trong execution
  (đã kiểm: không chuỗi token/`Bearer` nào trong `execution_data`). Bên Data API cũng ghi `data_api_logs`.
- Gọi từ workflow khác: node **Execute Workflow** → "From list"/By ID `secDataGet000001` → map 4 trường. Sub-workflow phải **published**.

### MCP `mcp.thu-ky` (đường dẫn `/mcp/thu-ky`, Streamable HTTP; bearer = credential `MCP thư ký – bearer`)
| Tool | Gọi | Tham số (Claude điền) |
|---|---|---|
| `lay_viec_den_han` | `data.get(nguon, tasks, {due:1})` | `nguon` |
| `tao_viec` | `data.post(tools-hub, tasks.create, …)` | `tieu_de`*, `ghi_chu`, `han` (ISO 8601), `uu_tien` (`thuong`/`khan`) |
| `xac_nhan_viec` | `data.post(nguon, tasks.<hanh_dong>, {code, minutes, by})` | `nguon`, `hanh_dong` (ack/done/snooze), `ma`, `phut`, `nguoi_bam` (email; trống = Chủ) |
| `lay_giay_to_sap_het_han` | `data.get(clinic-admin, documents, {expiring_within})` | `so_ngay` (mặc định 30) |
| `lay_lich_anh` | `data.get(tools-hub, schedule, {from,to})` | `tu_ngay`, `den_ngay` (trống = hôm nay → +6) |
Sai bearer → n8n trả 403. URL cho CT 231: `https://apps-prod.tail57f8f9.ts.net:8448/mcp/thu-ky` (tailnet, không qua Cloudflare).

## Cài lần đầu (dev hoặc prod) – thứ tự
0) `.env` có `SECRETARY_OWNER_EMAIL=<email Chủ>` (ADR-003; compose đã đặt `N8N_BLOCK_ENV_ACCESS_IN_NODE=false` để workflow đọc được biến này).
```bash
docker network inspect apps-api >/dev/null 2>&1 || docker network create apps-api   # prod: deploy.sh tự làm
docker compose cp workflows/. n8n:/tmp/wf/
# 1) Khung credential (id cố định). CHỈ lần đầu – chạy lại sẽ ghi đè token đã nhập!
docker compose exec -T n8n n8n import:credentials --input=/tmp/wf/credentials.template.json
# 2) Workflow
for f in secretary-data-get secretary-data-post secretary-mcp-server; do
  docker compose exec -T n8n n8n import:workflow --input=/tmp/wf/$f.json; done
# 3) Publish (n8n 2.x: sub-workflow chưa publish thì không gọi được)
for id in secDataGet000001 secDataPost00001 secMcpServer0001; do
  docker compose exec -T n8n n8n publish:workflow --id=$id; done
docker compose exec -T n8n rm -rf /tmp/wf
```
4) **Anh / tổng quản nhập token** trong n8n UI → Credentials (không qua git/nháp/nhật ký):
   - `Data API – clinic-admin` (Header Auth): Name `Authorization`, Value `Bearer <token>` – cấp bằng `php artisan data-api:token n8n --scope=read:tasks --scope=read:documents --scope=read:recipients --scope=write:tasks.ack --scope=write:tasks.done --scope=write:tasks.snooze` (clinic-admin).
   - `Data API – tools-hub` (Header Auth): như trên, token tools-hub `--scope=read:tasks --scope=read:schedule --scope=read:availability --scope=read:settings --scope=write:tasks.create --scope=write:tasks.ack --scope=write:tasks.done --scope=write:tasks.snooze`.
   - `MCP thư ký – bearer` (Bearer Auth): token ngẫu nhiên (`openssl rand -hex 32`), đưa cho thư ký Claude CT 231.

Cập nhật workflow về sau: chỉ bước 2 + 3 (import giữ `id` → ghi đè workflow cùng id; KHÔNG import lại credential).

## Xuất (export) từ n8n ra repo
```bash
docker compose exec -T n8n n8n export:workflow --id=<id> --pretty --output=/tmp/<slug>.json   # ra mảng 1 phần tử – import nhận cả 2 dạng
docker compose cp n8n:/tmp/<slug>.json workflows/<slug>.json
# xem diff, bỏ trường không cần (pinData, versionId, shared…), kiểm không có token, commit trên nhánh claude/...
```

## Còn lại – pha Google / P11 (KHÔNG làm ở PR này, nháp `apps/n8n/2026-12-01-secretary-workflows.md`)
| Mục nháp | Việc | Chờ |
|---|---|---|
| 2 | Tin sáng 07:30 (Schedule Trigger → `data.get` tasks/schedule/settings → soạn qua CT 231 hoặc mẫu cố định → Google Chat kênh riêng anh) | Google Chat app + OAuth (anh cấp quyền) |
| 3 | Nhắc tới khi xác nhận: thẻ có nút `Đã xem` / `Xong` / `Nhắc lại 10/30/60` → `data.post tasks.ack/done/snooze`; nhắc lại 10 phút; giờ im lặng từ `settings` | Google Chat + URL nhận nút (`/webhook/*`, P11) |
| 4 | Nhân viên: space nhóm, @tên (`recipients.chat_space`); kiểm tin 1–1 ngoài miền | Google Chat + anh thêm bot vào space |
| 5 | Hạn giấy tờ 90/30/7 ngày (`data.get clinic-admin documents`) → Google Chat | Google Chat; clinic-admin prod chạy |
| 7 | URL nút Google Chat qua Cloudflare tunnel `/webhook/*` | Phiên hạ tầng (P11) |
