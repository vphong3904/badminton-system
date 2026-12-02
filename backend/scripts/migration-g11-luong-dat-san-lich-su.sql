-- G11.A1 — Gói G11 (luồng đặt sân / lịch sử / cộng đồng): mở rộng lý do báo cáo cộng đồng.
-- Thêm 'spam', 'harassment' (bài tìm người / nhóm) bên cạnh 'slow_approval' (phí sự kiện) đã có từ G7.12.
-- DatSan.LyDoHuy/NgayHuy và ThanhToan='failed' đã có; riêng DatSan.NguoiHuy thêm giá trị 'admin' (bên dưới) để phân biệt
-- Admin từ chối thanh toán thay chủ sân với chủ sân tự từ chối.
-- Chạy 1 lần trên DB cũ (DB mới dùng db_sancaulong.sql đã gộp sẵn). Các task G11 sau (G11.D4, G11.J1) nối thêm vào file này.
ALTER TABLE BaoCaoViPham
  MODIFY LyDo ENUM('misleading','fraud','inappropriate','other','slow_approval','spam','harassment') NOT NULL
  COMMENT 'slow_approval = khách khiếu nại chủ sân duyệt chậm phí sự kiện; spam/harassment = báo cáo bài/nhóm cộng đồng';

-- G11.A4 — DatSan.NguoiHuy thêm 'admin' (Admin từ chối thanh toán thay chủ sân → hủy luôn đơn; trước đó ghi nhầm 'owner').
-- 'admin' đặt CUỐI danh sách để không đổi chỉ số của các giá trị cũ. Dòng cũ giữ nguyên (không có cách biết lần nào do Admin;
-- muốn truy lại thì xem NhatKyHeThong hanhDong='tu_choi_thanh_toan', nguoiThucHien có vai trò admin).
ALTER TABLE DatSan
  MODIFY NguoiHuy ENUM('customer','owner','system','admin') NULL
  COMMENT 'ai hủy: customer | owner (chủ sân) | system (tự động) | admin (Admin từ chối thanh toán thay chủ sân, G11.A4)';

-- G11.D4 — Index cho danh sách Lịch đặt của khách (GET /khach/dat-san?loc=…): lọc theo MaKhachHang, mặc định xếp NgayTao DESC.
-- IDX_DatSan_KhachHang (MaKhachHang, TrangThai) vẫn giữ cho các truy vấn lọc theo trạng thái.
ALTER TABLE DatSan ADD KEY IDX_DatSan_KhachHang_NgayTao (MaKhachHang, NgayTao);

-- G11.J1 — Hạn duyệt thanh toán 3 mức (tính từ lúc khách gửi ảnh đến giờ chơi sớm nhất của đợt):
--   > confirm_long_threshold_minutes (1440 = 24 giờ) → confirm_long_minutes (120 = 2 giờ)
--   từ urgent_threshold_minutes (120) đến 1440        → confirm_minutes (30 phút, giữ nguyên)
--   < urgent_threshold_minutes (120 = 2 giờ)          → confirm_urgent_minutes (15 phút, giữ nguyên)
-- Mốc nhắc chủ sân: 60,30,20,10,5 (mốc >= tổng hạn của đơn thì bỏ). Sự kiện có phí giữ luật cũ (ngưỡng 60', 30'/15') trong code (Q19).
-- Đơn bị tự hủy quá hạn duyệt ghi DatSan.NguoiHuy='system', DatSan.LyDoHuy='Qua han duyet' (không cần cột mới).
-- confirm_reminder_minutes (khóa cũ, đã bị bỏ từ G9.C) không còn được đọc ở đâu nữa.
INSERT INTO CauHinhHeThong (KhoaCauHinh, GiaTri, MoTa) VALUES
  ('confirm_long_minutes', '120', 'Hạn chủ sân xác nhận (phút) mức dài: đơn còn HƠN confirm_long_threshold_minutes phút tới giờ chơi lúc khách gửi ảnh (G11.J)'),
  ('confirm_long_threshold_minutes', '1440', 'Còn HƠN số phút này (24 giờ) đến giờ chơi lúc gửi ảnh thì dùng hạn mức dài confirm_long_minutes (G11.J)')
ON DUPLICATE KEY UPDATE GiaTri = VALUES(GiaTri), MoTa = VALUES(MoTa);

UPDATE CauHinhHeThong SET GiaTri = '120',
  MoTa = 'Còn dưới số phút này (2 giờ) đến giờ chơi lúc gửi ảnh thì coi là đặt gấp (G11.J; sự kiện có phí vẫn dùng ngưỡng 60)'
  WHERE KhoaCauHinh = 'urgent_threshold_minutes';
UPDATE CauHinhHeThong SET GiaTri = '60,30,20,10,5',
  MoTa = 'Mốc nhắc chủ sân (phút còn lại đến HanXacNhan) khi chờ duyệt thanh toán, mốc lớn hơn hoặc bằng tổng hạn thì bỏ (G9.C, G11.J)'
  WHERE KhoaCauHinh = 'confirm_reminder_steps';
UPDATE CauHinhHeThong SET
  MoTa = 'Hạn chủ sân xác nhận (phút) mức giữa: đơn còn từ urgent_threshold_minutes đến confirm_long_threshold_minutes phút tới giờ chơi lúc khách gửi ảnh (G11.J)'
  WHERE KhoaCauHinh = 'confirm_minutes';
DELETE FROM CauHinhHeThong WHERE KhoaCauHinh = 'confirm_reminder_minutes';

-- G11.J5 + G11.J12 — Loại thông báo mới: 'payment_auto_cancelled' (khách: đơn tự hủy do chủ sân không duyệt kịp),
-- 'refund_declined' (chủ sân từ chối hoàn tiền). Danh sách DƯỚI ĐÂY là bản ĐẦY ĐỦ (gộp cả 'refund_expiring', 'booking_moved',
-- 'payment_auto_confirmed' vốn bị bản MODIFY của G8 bỏ sót) để không làm rớt giá trị nào đang dùng trong code.
ALTER TABLE ThongBao
  MODIFY Loai ENUM(
    'booking_created','payment_success','payment_failed','booking_cancelled','new_booking_for_owner','system',
    'refund_requested','refund_completed','complaint_received','complaint_resolved','owner_warning','owner_banned',
    'review_received','review_replied','review_hidden','review_sent','review_reminder',
    'refund_reminder','refund_escalated','refund_received','refund_not_received','hold_expiring','confirm_expiring','checkin_success',
    'event_registered','event_accepted','event_rejected','event_removed','event_updated','event_cancelled','event_reminder','event_hidden',
    'event_payment_submitted','event_payment_confirmed','event_payment_rejected','event_payment_expired',
    'post_joined','post_left','post_cancelled','post_ended','member_removed',
    'team_request','team_accepted','team_rejected','team_disbanded','team_owner_changed',
    'community_hidden','community_removed','report_processed',
    'refund_expiring','booking_moved','payment_auto_confirmed',
    'payment_auto_cancelled','refund_declined'
  ) NOT NULL;

-- G11.J12 — Chủ sân từ chối hoàn tiền cho đơn tự hủy quá hạn duyệt: HoanTien.TrangThai thêm 'declined' (đặt CUỐI để không đổi
-- chỉ số giá trị cũ) + lý do + thời điểm. ThanhToan.TrangThaiHoanTien giữ 'processing' khi declined (không đổi ENUM cột cũ).
ALTER TABLE HoanTien
  MODIFY TrangThai ENUM('waiting_info','processing','refunded','received','not_received','escalated','declined') NOT NULL,
  ADD COLUMN LyDoTuChoi  VARCHAR(500) NULL COMMENT 'lý do chủ sân từ chối hoàn (G11.J12) hoặc lý do khoản hoàn bị chốt không hoàn (G11.K4)' AFTER NgayLeoThang,
  ADD COLUMN NgayTuChoi  DATETIME NULL AFTER LyDoTuChoi;
