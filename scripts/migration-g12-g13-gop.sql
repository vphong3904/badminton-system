-- =====================================================================
-- MIGRATION GỘP G12 + G13  (db_sancaulong)
--   G12: gỡ tính năng Sự kiện
--   G13: cộng đồng theo cơ sở  (BaiTimNguoi.MaCoSo / TenSan / LyDoDong, DoiNhom.LyDoDong)
--        => sửa lỗi  "Unknown column 'b.MaCoSo' in 'SELECT'"
--
-- Cách chạy: dán nguyên file / chạy bằng
--     mysql -u root -p < migration-g12-g13-gop.sql
-- - Chạy lại bao nhiêu lần cũng được: mỗi bước tự kiểm tra cột/khóa/bảng đã có chưa.
-- - Không dùng DELIMITER / PROCEDURE nên chạy được trong mọi client (CLI, Workbench, DBeaver, phpMyAdmin).
-- - SAO LƯU DB TRƯỚC KHI CHẠY: G12 xóa vĩnh viễn dữ liệu sự kiện (bảng SuKien, ...).
-- =====================================================================
SET NAMES utf8mb4;
USE db_sancaulong;

SET @OLD_SQL_SAFE_UPDATES = @@SQL_SAFE_UPDATES;
SET SQL_SAFE_UPDATES = 0;          -- Workbench mặc định bật, sẽ chặn UPDATE/DELETE không có khóa
SET @OLD_FK_CHECKS = @@FOREIGN_KEY_CHECKS;

-- =====================================================================
-- PHẦN 1. G13 — CỘNG ĐỒNG THEO CƠ SỞ
-- =====================================================================

-- 1.1 BaiTimNguoi.MaCoSo
SET @s = (SELECT IF(COUNT(*) = 0,
  'ALTER TABLE BaiTimNguoi ADD COLUMN MaCoSo INT UNSIGNED NULL AFTER MaDatSan',
  'DO 0')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'BaiTimNguoi' AND COLUMN_NAME = 'MaCoSo');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 1.2 BaiTimNguoi.TenSan
SET @s = (SELECT IF(COUNT(*) = 0,
  'ALTER TABLE BaiTimNguoi ADD COLUMN TenSan VARCHAR(255) NULL AFTER MaCoSo',
  'DO 0')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'BaiTimNguoi' AND COLUMN_NAME = 'TenSan');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 1.3 BaiTimNguoi.LyDoDong
SET @s = (SELECT IF(COUNT(*) = 0,
  'ALTER TABLE BaiTimNguoi ADD COLUMN LyDoDong VARCHAR(20) NULL AFTER TenSan',
  'DO 0')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'BaiTimNguoi' AND COLUMN_NAME = 'LyDoDong');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 1.4 Chỉ mục + khóa ngoại BaiTimNguoi.MaCoSo -> CoSo
SET @s = (SELECT IF(COUNT(*) = 0,
  'ALTER TABLE BaiTimNguoi ADD KEY IDX_BaiTimNguoi_CoSo (MaCoSo)',
  'DO 0')
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'BaiTimNguoi' AND INDEX_NAME = 'IDX_BaiTimNguoi_CoSo');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @s = (SELECT IF(COUNT(*) = 0,
  'ALTER TABLE BaiTimNguoi ADD CONSTRAINT FK_BaiTimNguoi_CoSo FOREIGN KEY (MaCoSo) REFERENCES CoSo(MaCoSo)',
  'DO 0')
  FROM information_schema.TABLE_CONSTRAINTS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'BaiTimNguoi'
   AND CONSTRAINT_NAME = 'FK_BaiTimNguoi_CoSo' AND CONSTRAINT_TYPE = 'FOREIGN KEY');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 1.5 Bài cũ có liên kết đơn: suy ra cơ sở + tên sân từ đơn
UPDATE BaiTimNguoi b
  JOIN DatSan d ON d.MaDatSan = b.MaDatSan
  JOIN San s ON s.MaSan = d.MaSan
   SET b.MaCoSo = s.MaCoSo, b.TenSan = s.TenSan
 WHERE b.MaCoSo IS NULL;

-- 1.6 DoiNhom.LyDoDong
SET @s = (SELECT IF(COUNT(*) = 0,
  'ALTER TABLE DoiNhom ADD COLUMN LyDoDong VARCHAR(20) NULL AFTER NgayGo',
  'DO 0')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'DoiNhom' AND COLUMN_NAME = 'LyDoDong');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 1.7 Cấu hình cộng đồng (chỉ thêm nếu chưa có, không ghi đè giá trị admin đã chỉnh)
INSERT IGNORE INTO CauHinhHeThong (KhoaCauHinh, GiaTri, MoTa) VALUES
 ('community_max_open_posts', '5',  'Số bài tìm người đang mở tối đa mỗi người'),
 ('community_max_owned_teams', '3', 'Số đội nhóm tối đa một người đang làm trưởng nhóm'),
 ('community_post_max_days', '60',  'Số ngày tối đa từ hôm nay đến ngày chơi của bài tìm người');

-- =====================================================================
-- PHẦN 2. G12 — GỠ TÍNH NĂNG SỰ KIỆN
-- (Không còn bước chặn bằng SIGNAL: toàn bộ dữ liệu sự kiện bị xóa. Đã sao lưu DB chưa?)
-- =====================================================================

-- 2.1 Xóa khóa sân do sự kiện tạo ra TRƯỚC khi bỏ cột MaSuKien (không thì sân bị khóa vĩnh viễn)
SET @s = (SELECT IF(COUNT(*) > 0,
  'DELETE FROM KhoaSan WHERE MaSuKien IS NOT NULL',
  'DO 0')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'KhoaSan' AND COLUMN_NAME = 'MaSuKien');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 2.2 Bỏ khóa ngoại KhoaSan.MaSuKien (nếu có)
SET @fk = (SELECT MAX(CONSTRAINT_NAME)
  FROM information_schema.KEY_COLUMN_USAGE
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'KhoaSan'
   AND COLUMN_NAME = 'MaSuKien' AND REFERENCED_TABLE_NAME IS NOT NULL);
SET @s = IF(@fk IS NULL, 'DO 0', CONCAT('ALTER TABLE KhoaSan DROP FOREIGN KEY `', @fk, '`'));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 2.3 Bỏ chỉ mục chỉ gồm đúng cột MaSuKien (nếu có)
SET @idx = (SELECT MAX(t.INDEX_NAME) FROM (
    SELECT INDEX_NAME
      FROM information_schema.STATISTICS
     WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'KhoaSan' AND INDEX_NAME <> 'PRIMARY'
     GROUP BY INDEX_NAME
    HAVING COUNT(*) = 1 AND MAX(COLUMN_NAME) = 'MaSuKien') t);
SET @s = IF(@idx IS NULL, 'DO 0', CONCAT('ALTER TABLE KhoaSan DROP INDEX `', @idx, '`'));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 2.4 Bỏ cột KhoaSan.MaSuKien
SET @s = (SELECT IF(COUNT(*) > 0,
  'ALTER TABLE KhoaSan DROP COLUMN MaSuKien',
  'DO 0')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'KhoaSan' AND COLUMN_NAME = 'MaSuKien');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 2.5 Bỏ bảng sự kiện (con trước, cha sau)
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS ChungTuSuKien;
DROP TABLE IF EXISTS ThanhToanSuKien;
DROP TABLE IF EXISTS DangKySuKien;
DROP TABLE IF EXISTS HangMucSuKien;
DROP TABLE IF EXISTS SuKien;
SET FOREIGN_KEY_CHECKS = @OLD_FK_CHECKS;

-- 2.6 ThongBao: xóa thông báo sự kiện, dọn giá trị ngoài danh sách rồi thu hẹp ENUM
DELETE FROM ThongBao WHERE Loai LIKE 'event\_%';

UPDATE ThongBao SET LoaiThamChieu = NULL, MaThamChieu = NULL
 WHERE LoaiThamChieu IS NOT NULL
   AND LoaiThamChieu NOT IN ('booking','payment','venue','complaint','player_post','team');

UPDATE ThongBao SET Loai = 'system'
 WHERE Loai NOT IN (
    'booking_created','payment_success','payment_failed','booking_cancelled','new_booking_for_owner','system',
    'refund_requested','refund_completed','complaint_received','complaint_resolved','owner_warning','owner_banned',
    'review_received','review_replied','review_hidden','review_sent','review_reminder',
    'refund_reminder','refund_escalated','refund_received','refund_not_received','hold_expiring','confirm_expiring','checkin_success',
    'post_joined','post_left','post_cancelled','post_ended','member_removed',
    'team_request','team_accepted','team_rejected','team_disbanded','team_owner_changed',
    'community_hidden','community_removed','report_processed',
    'refund_expiring','booking_moved','payment_auto_confirmed',
    'payment_auto_cancelled','refund_declined');

ALTER TABLE ThongBao
  MODIFY Loai ENUM(
    'booking_created','payment_success','payment_failed','booking_cancelled','new_booking_for_owner','system',
    'refund_requested','refund_completed','complaint_received','complaint_resolved','owner_warning','owner_banned',
    'review_received','review_replied','review_hidden','review_sent','review_reminder',
    'refund_reminder','refund_escalated','refund_received','refund_not_received','hold_expiring','confirm_expiring','checkin_success',
    'post_joined','post_left','post_cancelled','post_ended','member_removed',
    'team_request','team_accepted','team_rejected','team_disbanded','team_owner_changed',
    'community_hidden','community_removed','report_processed',
    'refund_expiring','booking_moved','payment_auto_confirmed',
    'payment_auto_cancelled','refund_declined'
  ) NOT NULL,
  MODIFY LoaiThamChieu ENUM('booking','payment','venue','complaint','player_post','team') NULL
    COMMENT 'de app/web dieu huong khi bam vao';

-- 2.7 CauHinhHeThong: bỏ cấu hình sự kiện
DELETE FROM CauHinhHeThong WHERE KhoaCauHinh LIKE 'event\_%';

-- 2.8 BaoCaoViPham: xóa báo cáo sự kiện KHÔNG được Gay tham chiếu (dòng được tham chiếu giữ lại làm di sản)
DELETE b FROM BaoCaoViPham b
 WHERE b.LoaiDoiTuong = 'event'
   AND NOT EXISTS (SELECT 1 FROM Gay g WHERE g.MaBaoCao = b.MaBaoCao);

ALTER TABLE BaoCaoViPham
  MODIFY LoaiDoiTuong ENUM('event','player_post','team') NOT NULL DEFAULT 'player_post',
  MODIFY TrangThai ENUM('pending','upheld','dismissed','rejected') NOT NULL DEFAULT 'pending',
  MODIFY HanhDong ENUM('none','hide','cancel','remove') NULL;

-- =====================================================================
-- Khôi phục thiết lập phiên
-- =====================================================================
SET SQL_SAFE_UPDATES = @OLD_SQL_SAFE_UPDATES;
SET FOREIGN_KEY_CHECKS = @OLD_FK_CHECKS;

-- Kiểm tra nhanh sau khi chạy (nên thấy MaCoSo, TenSan, LyDoDong):
SELECT COLUMN_NAME FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'BaiTimNguoi'
   AND COLUMN_NAME IN ('MaCoSo','TenSan','LyDoDong');
