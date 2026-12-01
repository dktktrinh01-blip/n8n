# ADR-003 – Trường `by` (email người bấm) cho `tasks.ack|done|snooze` + email Chủ từ biến môi trường

- Ngày: 2026-12-01
- Trạng thái: Đã chốt
- Người quyết định: tổng quản CT 221 giao (theo thay đổi clinic-admin đã lên prod); thợ Code VM 220 ghi
- Bổ sung: ADR-002 (hàm `data.post`, MCP `xac_nhan_viec`)

## Bối cảnh
clinic-admin (prod) đổi luật: lệnh `tasks.ack|done|snooze` BẮT BUỘC trường `by` = email người bấm, và người đó phải là
người nhận / người giao / Chủ. Thiếu → 422, người khác → 403 `not_assignee`.
Trước đây MCP `xac_nhan_viec` gửi `by: 'thu-ky-claude'` → sẽ bị 403/422.
Email Chủ không được viết cứng vào JSON workflow (repo / mirror GitHub).

n8n 2.x mặc định chặn `$env` trong node (`N8N_BLOCK_ENV_ACCESS_IN_NODE` mặc định chặn). Đã đọc mã `n8nio/n8n:2.49.9`
(`n8n-workflow/dist/.../workflow-data-proxy-env-provider.js`, `expression.js`): công tắc là **tất cả hoặc không** –
`false` thì `$env` = toàn bộ `process.env`, không có danh sách cho phép từng biến.

## Phương án đã cân nhắc
1. Viết cứng email Chủ vào JSON – bỏ: trái yêu cầu, lộ email ở repo/mirror.
2. `$vars` (Variables của n8n) – bỏ: tính năng có giấy phép (Enterprise), bản community không dùng được.
3. Lấy email Chủ từ Data API (tools-hub `settings`) – bỏ: thêm 1 lần gọi + phụ thuộc tools-hub cho cả lệnh clinic-admin.
4. Data table / static data của n8n – bỏ: phải nạp tay qua UI/API, không đi theo `.env` + deploy.
5. **Biến môi trường `SECRETARY_OWNER_EMAIL` + `N8N_BLOCK_ENV_ACCESS_IN_NODE=false`** – chọn (cách hợp lệ duy nhất đọc env trong node ở 2.49.9).

## Quyết định
- `compose.yml` service `n8n`: `SECRETARY_OWNER_EMAIL: ${SECRETARY_OWNER_EMAIL:-}` (giá trị ở `.env`, mẫu `.env.example`)
  và `N8N_BLOCK_ENV_ACCESS_IN_NODE: "false"`.
- `data.post` (node "Kiểm danh sách trắng"):
  - `by` vẫn trong danh sách trắng (clinic-admin + tools-hub).
  - `tasks.ack|done|snooze` (clinic-admin, và tools-hub cho đồng nhất) thiếu `by` → tự điền `$env.SECRETARY_OWNER_EMAIL`;
    biến trống / bị chặn → 422 cục bộ "thiếu by…", không gọi API.
  - clinic-admin: `by` không phải email → 422 cục bộ (đỡ một vòng 422 từ API).
- MCP `xac_nhan_viec`: thêm tham số tuỳ chọn `nguoi_bam` (email); trống → không gửi `by` → `data.post` điền email Chủ.
  Bỏ chuỗi cố định `thu-ky-claude`.

## Lý do
Một chỗ giữ email Chủ (`.env`, cùng chỗ với các giá trị máy), không nằm trong git; mọi bên gọi `data.post`
(MCP, Google Chat sau này) cùng được điền mặc định; người bấm thật (nhân viên) truyền email riêng.

## Hệ quả / giảm thiểu
- **Mở `$env` = mọi biểu thức / Code node thấy toàn bộ env của container n8n**, gồm `N8N_ENCRYPTION_KEY`, `DB_POSTGRESDB_PASSWORD`.
  Chấp nhận vì: n8n chỉ 1 người sửa workflow (anh / Claude qua PR), workflow nguồn gốc là repo, sửa qua PR.
  Luật review: workflow trong `workflows/` chỉ được đọc `$env.SECRETARY_OWNER_EMAIL`; `$env` khác = từ chối PR.
- Việc sau (đề xuất, PR riêng): chuyển bí mật sang dạng `_FILE` (`N8N_ENCRYPTION_KEY_FILE`, `DB_POSTGRESDB_PASSWORD_FILE`)
  để `process.env` không còn chứa giá trị bí mật; hoặc bỏ `false` nếu n8n có danh sách cho phép từng biến.
- Prod: thêm `SECRETARY_OWNER_EMAIL=<email Chủ>` vào `/srv/n8n/.env` **trước** deploy; `deploy.sh` (compose up) tạo lại container;
  rồi import + publish lại `data.post` + `mcp.thu-ky` (bước 2 + 3 `workflows/README.md`). Thiếu biến → ack/done/snooze không `by` trả 422 cục bộ.
- Đổi trường/luật của lệnh: cập nhật `infra/conventions/DATA-API.md` cùng lúc (phiên hạ tầng).
