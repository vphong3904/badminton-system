-- =====================================================================
-- MIGRATION G18 — Chat cộng đồng: đếm tin chưa đọc theo phòng (db_sancaulong)
--   Thêm ThanhVienPhong.MaTinDaDoc: mã tin lớn nhất người đó đã đọc trong phòng (chỉ tăng, không lùi).
--   Backfill = mã tin lớn nhất hiện có của phòng, để dữ liệu cũ không hiện số chưa đọc lớn.
--   Chạy lại nhiều lần được (chỉ backfill ở lần thêm cột đầu tiên). SAO LƯU DB TRƯỚC KHI CHẠY.
-- =====================================================================
SET NAMES utf8mb4;
USE db_sancaulong;

SET @can = (SELECT COUNT(*) = 0
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ThanhVienPhong' AND COLUMN_NAME = 'MaTinDaDoc');

SET @s = IF(@can,
  "ALTER TABLE ThanhVienPhong ADD COLUMN MaTinDaDoc INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Mã tin lớn nhất đã đọc trong phòng (G18)' AFTER NgayRoi",
  'DO 0');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @s = IF(@can,
  'UPDATE ThanhVienPhong tv SET tv.MaTinDaDoc = COALESCE((SELECT MAX(t.MaTin) FROM TinNhan t WHERE t.MaPhong = tv.MaPhong), 0)',
  'DO 0');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
