# Backend — API đặt sân cầu lông
Node.js 20+ / Express 5 / MySQL 8 (zod, JWT). Tiếng Việt không dấu cho tên code/DB. Lớp: `routes → validators(zod) → controllers → services (SQL + nghiệp vụ)`.

## Chạy
```
cp .env.example .env        # điền DB_*, JWT_SECRET (BANK_* là tài khoản dự phòng, tùy chọn)
# tạo DB: chạy db_sancaulong.sql trước, rồi db_sancaulong_data.sql (schema và dữ liệu mẫu tách riêng)
npm install
npm run dev                 # http://localhost:3000/api · Swagger: /api-docs
npm run seed:admin          # tạo tài khoản admin
npm test                    # node --test (một số test "DB:" cần MySQL thật)
```
DB tạo trước 11/2026: chạy thêm các `scripts/migration-*.sql` theo thứ tự thời gian (xem tên file); riêng G8 chạy `scripts/migration-g8-community.sql`. DB mới chạy lần lượt `db_sancaulong.sql` rồi `db_sancaulong_data.sql` (hai file đã cập nhật G8.1).

## Nhóm API (mount ở `src/app.js`)
| Tiền tố | Ai dùng | Ghi chú |
|---|---|---|
| `/api/tai-khoan` | mọi vai trò | đăng ký/đăng nhập (`/dang-nhap` mobile, `/dang-nhap-web` web), hồ sơ, đổi mật khẩu |
| `/api/khach` | khách (mobile) | cơ sở/sân/lịch ngày, đặt lẻ/cố định/nhiều sân (`/dat-san/nhieu`), hủy, đánh giá, khiếu nại, yêu thích |
| `/api/khach/chat` | thành viên phòng cộng đồng | lịch sử tin nhắn, gửi tin REST dự phòng, danh sách thành viên; realtime qua Socket.IO |
| `/api/thanh-toan` | khách | `GET /:maDatSan/qr`, `POST /:maDatSan/anh-chuyen-khoan` (multipart `anhChuyenKhoan`) |
| `/api/thong-bao` | mọi vai trò | danh sách, chưa đọc, đánh dấu đã đọc |
| `/api/chu-san` | chủ sân (web) | onboarding, cơ sở/sân/giá/khóa sân, đơn + xác nhận/từ chối thanh toán, hoàn tiền, báo cáo, đánh giá |
| `/api/quan-tri` | admin (web) | duyệt chủ sân, tài khoản, hoàn tiền trả muộn, khiếu nại, đánh giá, đóng/xóa sân-cơ sở, nhật ký |

Hợp đồng chi tiết từng endpoint: `../docs/agent/features/<chức năng>/api.md` (nguồn sự thật) + Swagger. Lịch sử đổi API: `../docs/agent/CHANGELOG-API.md`.

## Tiền
Khách chuyển khoản **trực tiếp cho chủ sân** (QR VietQR theo tài khoản ngân hàng chủ sân trong `HoSoChuSan`), gửi ảnh chuyển khoản, chủ sân xác nhận đã nhận. Hệ thống không giữ/chuyển/hoàn tiền; hoàn tiền do chủ sân tự chuyển rồi bấm hoàn thành. Không có luồng rút tiền.

## Job nền
`src/jobs/hanHoan.js` (G4.5): khoản hoàn `processing/not_received` quá `HanHoan` (`refund_deadline_hours`) → nhắc chủ sân 1 lần; quá thêm `refund_grace_hours` → `escalated` + báo Admin (chu kỳ `JOB_HAN_HOAN_PHUT`, mặc định 10 phút; tắt khi `NODE_ENV=test`).
`src/jobs/hoanThanhDon.js`: đơn `confirmed` qua giờ chơi → `completed` + nhắc đánh giá (chu kỳ `JOB_HOAN_THANH_PHUT`, mặc định 5 phút; tắt khi `NODE_ENV=test`).

## Swagger
Mở `/api-docs`; với API cần đăng nhập: đăng nhập trước, copy `maTruyCap`, bấm **Authorize**, dán token (không cần chữ `Bearer`). JSON: `/api-docs/openapi.json`.


## Cộng đồng — Chat (G8.1–G8.2)
- Migration DB cũ: chạy `scripts/migration-g8-community.sql` sau các migration nền trước đó. DB mới: `db_sancaulong.sql` đã bao gồm schema G8.1. `db_sancaulong_data.sql` có seed các cấu hình cộng đồng mặc định.
- `GET /api/khach/chat/:maPhong/tin-nhan?truocMaTin=...` tải 50 tin cũ hơn; `?sauMaTin=...` tải 50 tin mới hơn để bù sau khi reconnect. Không truyền đồng thời hai cursor.
- `POST /api/khach/chat/:maPhong/tin-nhan` body `{ "noiDung": "..." }`; văn bản 1–1000 ký tự. REST và socket dùng chung `guiTinNhan`, lưu DB trước rồi mới phát `chat:tin-moi`.
- `GET /api/khach/chat/:maPhong/thanh-vien` trả danh sách thành viên active.
- Socket.IO xác thực JWT như REST. Client phát `chat:vao {maPhong}` để vào room và `chat:roi {maPhong}` để rời room; `chat:gui {maPhong, noiDung}` có ack `{ok, tinNhan}` hoặc `{ok:false, loi}`. Server phát `chat:tin-moi` sau khi commit.
- Chỉ thành viên `active` được truy cập; gửi tin yêu cầu phòng `open`. Thành viên active vẫn đọc được lịch sử khi phòng `readonly`. Thành viên `left`/`removed` bị từ chối. Giới hạn 20 tin/người/phút dùng chung giữa REST và socket; vượt giới hạn trả HTTP 429 / mã `RATE_LIMITED` (socket ack cùng mã).

### G8.5–G8.6: Cộng đồng Admin + realtime

- Seed báo cáo bài/đội nhóm (cần có dữ liệu cộng đồng và ít nhất 2 khách active): `npm run seed:congdong`.
- API báo cáo cộng đồng và quản trị nội dung: xem `docs/agent/features/community/api.md` và Swagger `/api-docs`.
- Socket server events: `thong-bao:moi`, `dat-san:cap-nhat`, `lich-san:doi` (`cacSlot`), `bao-cao:moi`, `chat:*`.
- Socket chỉ là tín hiệu; tải REST để đối chiếu trạng thái mới nhất. Các thay đổi G8.6 phát sau khi nghiệp vụ DB commit.
