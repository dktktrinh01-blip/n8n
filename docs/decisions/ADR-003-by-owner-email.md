# ADR-003 – Trường `by` (email người bấm) cho `tasks.ack|done|snooze` + email Chủ trong node "Cấu hình"

- Ngày: 2026-12-01 (sửa cùng ngày theo review của tổng quản – bỏ cách mở biến môi trường)
- Trạng thái: Đã chốt
- Người quyết định: tổng quản CT 221 giao (theo thay đổi clinic-admin đã lên prod); thợ Code VM 220 ghi
- Bổ sung: ADR-002 (hàm `data.post`, MCP `xac_nhan_viec`)

## Bối cảnh
clinic-admin (prod) đổi luật: lệnh `tasks.ack|done|snooze` BẮT BUỘC trường `by` = email người bấm, và người đó phải là
người nhận / người giao / Chủ. Thiếu → 422, người khác → 403 `not_assignee`.
Trước đây MCP `xac_nhan_viec` gửi `by: 'thu-ky-claude'` → sẽ bị 403/422.
Cần một giá trị mặc định = email Chủ (tài khoản Chủ clinic-admin). Email này **không phải bí mật**; repo private.

## Phương án đã cân nhắc
1. **Biến môi trường + `N8N_BLOCK_ENV_ACCESS_IN_NODE=false`** – bỏ (bản đầu của PR #4 đã làm, tổng quản từ chối).
   Đọc mã `n8nio/n8n:2.49.9` (`workflow-data-proxy-env-provider.js`): công tắc là **tất cả hoặc không** – `false` thì
   `$env` = toàn bộ `process.env`, mọi biểu thức / Code node đọc được `N8N_ENCRYPTION_KEY`, mật khẩu DB.
   Rủi ro đó lớn hơn nhiều lợi ích "không ghi email vào JSON".
2. `$vars` (Variables của n8n) – bỏ: đã kiểm mã 2.49.9 – API Variables gắn `@Licensed('feat:variables')`,
   `VariablesService` ném `FeatureNotLicensedError` khi tạo biến không có giấy phép → bản community không tạo được biến.
3. Lấy email Chủ từ Data API (tools-hub `settings`) – bỏ: thêm 1 lần gọi + phụ thuộc tools-hub cho cả lệnh clinic-admin.
4. Data table / static data của n8n – bỏ: nạp tay qua UI/API, không đi theo git + deploy.
5. **Node Set "Cấu hình" đầu `data.post`, trường `owner_email`** – chọn.

## Quyết định
- `compose.yml` / `.env.example`: KHÔNG có `SECRETARY_OWNER_EMAIL`, KHÔNG có `N8N_BLOCK_ENV_ACCESS_IN_NODE`
  (n8n giữ mặc định chặn `$env`). Workflow trong `workflows/` không dùng `$env`.
- `data.post` (`workflows/secretary-data-post.json`):
  - Node đầu tiên sau trigger: **"Cấu hình"** (Set 3.4, giữ mọi trường đầu vào) – `owner_email = dktktrinh01@gmail.com`.
    Đây là chỗ DUY NHẤT giữ email Chủ; đổi Chủ = sửa 1 giá trị này qua PR rồi import + publish lại.
  - Node "Kiểm danh sách trắng" đọc `$('Cấu hình').first().json.owner_email`.
  - `tasks.ack|done|snooze` (clinic-admin, và tools-hub cho đồng nhất) thiếu `by` → tự điền email Chủ;
    `owner_email` trống → 422 cục bộ "thiếu by…", không gọi API.
  - clinic-admin: `by` không phải email → 422 cục bộ (đỡ một vòng 422 từ API).
- MCP `xac_nhan_viec`: tham số tuỳ chọn `nguoi_bam` (email); trống → không gửi `by` → `data.post` điền email Chủ.
  Bỏ chuỗi cố định `thu-ky-claude`.

## Lý do
Một chỗ giữ email Chủ, đi theo git + PR + deploy (không bước tay trên máy prod); không mở thêm bề mặt lộ bí mật.
Mọi bên gọi `data.post` (MCP, Google Chat sau này) cùng được điền mặc định; người bấm thật (nhân viên) truyền email riêng.

## Hệ quả
- Email Chủ nằm trong JSON workflow ở repo private (và mirror GitHub private) – chấp nhận, không phải bí mật.
- Luật review: workflow trong `workflows/` dùng `$env` = từ chối PR.
- Prod: không cần sửa `/srv/n8n/.env`; sau deploy import + publish lại `data.post` + `mcp.thu-ky` (bước 2 + 3 `workflows/README.md`).
- Đổi trường/luật của lệnh: cập nhật `infra/conventions/DATA-API.md` cùng lúc (phiên hạ tầng).
