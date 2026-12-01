# ADR-002 – Hàm chung `data.get` / `data.post` + MCP Server cho thư ký Claude

- Ngày: 2026-12-01
- Trạng thái: Đã chốt (bổ sung bởi ADR-003 – trường `by` = email người bấm)
- Người quyết định: anh (chốt 01/12/2026 11:36); thợ Code VM 220 ghi (lô tổng quản, bước 8 – phần không cần Google)
- Nguồn: `drafts` `apps/n8n/2026-12-01-secretary-workflows.md` (mục 1, 6), `assistant/secretary/2026-12-01-system-allocation.md`
  ("Cơ chế lấy dữ liệu"), `infra/conventions/DATA-API.md`

## Bối cảnh
Mỗi app giữ Postgres riêng; n8n và thư ký Claude chỉ lấy/ghi dữ liệu qua Data API của app (clinic-admin – vùng Vàng, Tools Hub module Thư ký – vùng Tím).
Cần một "hàm" chung trong n8n giữ token một chỗ, có nhật ký, và bọc thành tool cho Claude.

## Phương án đã cân nhắc
1. Mỗi workflow tự gọi HTTP + tự giữ token – bỏ: token rải nhiều nơi, không danh sách trắng chung.
2. **Hai sub-workflow `data.get` / `data.post` + MCP Server Trigger bọc lại** – chọn (đúng nháp).
3. n8n đọc thẳng DB app – bỏ: trái luật vùng dữ liệu (DATA-ZONES, mọi ghi qua app/API).

## Quyết định
- Sub-workflow `data.get(nguon, tai_nguyen, tham_so[, ben_goi])` (id `secDataGet000001`) và `data.post(nguon, lenh, du_lieu[, ben_goi])` (id `secDataPost00001`).
- `nguon` → base URL nội bộ: `clinic-admin` = `http://clinic-admin-app:8080/api/data/v1`, `tools-hub` = `http://tools-hub-app:8080/api/data/v1`.
  n8n join network Docker ngoài `apps-api` (compose.prod.yml + compose.override.yml); `deploy.sh` tạo `apps-api` nếu thiếu.
- Token: credential n8n kiểu Header Auth, **mỗi nguồn một credential, id + tên cố định** (`credDataClinicAd` "Data API – clinic-admin",
  `credDataToolsHub` "Data API – tools-hub"); giá trị anh/tổng quản nhập sau. `credentials.template.json` chỉ là khung (giá trị `DOI-TOKEN-THAT`).
- Danh sách trắng tài nguyên / tham số / lệnh / trường theo DATA-API.md, kiểm trong n8n **trước** khi gọi (lệch → 422 cục bộ, không gọi API).
  Kết quả chuẩn hoá `{ok, http, data, meta, loi, chi_tiet, nhat_ky}`; 401/403/404/409/422 giải thích rõ; lỗi mạng `http: 0`.
- Nhật ký gọi = execution n8n (lưu mọi execution, 14 ngày) + `ben_goi`; token không vào execution. Phía app ghi thêm `data_api_logs`.
- MCP Server Trigger `mcp.thu-ky` (id `secMcpServer0001`, đường dẫn `/mcp/thu-ky`, bearer = credential `credMcpSecretary` "MCP thư ký – bearer"):
  tool `lay_viec_den_han`, `tao_viec`, `xac_nhan_viec`, `lay_giay_to_sap_het_han`, `lay_lich_anh` → gọi 2 sub-workflow (Call n8n Workflow Tool + `$fromAI`).
- n8n 2.x: sub-workflow phải **publish** mới gọi được → README có bước `n8n publish:workflow`.

## Lý do
Một chỗ giữ token + danh sách trắng; thêm nguồn = 1 dòng cấu hình; Claude chỉ thấy 5 tool hẹp, không có CRUD tự do, không chạm vùng Đỏ.

## Hệ quả
- Thêm tài nguyên/lệnh mới: sửa node "Kiểm danh sách trắng" (2 workflow) + cập nhật `infra/conventions/DATA-API.md` cùng lúc.
- Prod cần: `clinic-admin-app` và `tools-hub-app` có alias trên `apps-api`; cấp token `n8n` ở 2 app (scope trong `workflows/README.md`); nhập 3 credential.
- Mục 2–5, 7 của nháp (Google Chat, tin sáng, nhắc, P11 `/webhook/*`) làm sau ở pha Google – khung việc trong `workflows/README.md`.
