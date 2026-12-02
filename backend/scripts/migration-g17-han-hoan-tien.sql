-- =====================================================================
-- Migration G17 · YC-1 — Hạn hoàn tiền: khách tự hủy 48 giờ, hệ thống tự hủy 24 giờ
-- Ngày soạn: 29/11/2026
-- Chạy SAU khi sao lưu DB. DB import mới từ db_sancaulong.sql đã cập nhật thì KHÔNG cần chạy file này.
-- Có thể chạy lại nhiều lần (idempotent). Không backfill HoanTien đang mở (giữ hạn cũ).
-- =====================================================================

-- 1) Khách tự hủy (loại cancel, overpay): 3 ngày (4320') -> 48 giờ (2880').
--    Chỉ đổi khi còn đúng giá trị mặc định cũ, tránh ghi đè giá trị admin đã chỉnh tay.
UPDATE CauHinhHeThong
SET GiaTri = '2880',
    MoTa   = 'Hạn chủ sân hoàn tiền (phút) khi khách tự hủy = 48 giờ; cũng dùng cho overpay (G17)'
WHERE KhoaCauHinh = 'refund_deadline_minutes_customer_cancel'
  AND GiaTri = '4320';

-- 2) Hệ thống tự hủy do chủ sân không duyệt kịp: khoá mới, 24 giờ (1440').
INSERT IGNORE INTO CauHinhHeThong (KhoaCauHinh, GiaTri, MoTa)
VALUES ('refund_deadline_minutes_auto_cancel', '1440',
        'Hạn chủ sân hoàn tiền (phút) khi hệ thống tự hủy do chủ sân không duyệt kịp = 24 giờ (G17)');

-- 3) Task thêm (G17.F): bộ mốc nhắc chủ sân hạn hoàn tiền = 48h, 24h, 12h, 6h, 60', 30', 10' (phút còn lại).
--    Chỉ đổi khi còn đúng giá trị mặc định cũ '1440,360,60' (không ghi đè giá trị admin đã chỉnh).
--    LƯU Ý: nếu DB lưu định dạng khác (khoảng trắng/JSON...) thì câu này không khớp -> không đổi gì; xem giá trị thật rồi sửa tay.
UPDATE CauHinhHeThong
SET GiaTri = '2880,1440,720,360,60,30,10'
WHERE KhoaCauHinh = 'refund_reminder_steps_long'
  AND GiaTri = '1440,360,60';

-- 4) G17.D (YC-4): KHÔNG sửa dữ liệu đội nhóm cũ. Đội cũ nhập khu vực gõ tay sẽ có tinhThanh/quanHuyen = null
--    và bắt trưởng nhóm chọn lại khi mở form sửa. Xem các đội cần chọn lại (khu vực không đúng dạng "<quận>, <tỉnh>" hoặc "<tỉnh>"):
-- SELECT MaDoi, TenNhom, KhuVuc FROM DoiNhom
--  WHERE TrangThai = 'active' AND KhuVuc IS NOT NULL AND (KhuVuc LIKE '%,%,%' OR KhuVuc NOT REGEXP '^[^,]+(, [^,]+)?$');

-- Kiểm tra nhanh sau khi chạy:
-- SELECT KhoaCauHinh, GiaTri FROM CauHinhHeThong WHERE KhoaCauHinh LIKE 'refund_deadline_minutes_%';
-- Kỳ vọng: customer_cancel=2880, owner_cancel=30, auto_cancel=1440
-- SELECT GiaTri FROM CauHinhHeThong WHERE KhoaCauHinh='refund_reminder_steps_long';  -- kỳ vọng 2880,1440,720,360,60,30,10
