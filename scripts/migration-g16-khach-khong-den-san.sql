-- =====================================================================
-- MIGRATION G16 — Khách không check-in = "không đến sân" (db_sancaulong)
--   Thêm DatSan.KhongDenSan: 1 khi đơn app đã xác nhận (confirmed) mà qua giờ kết thúc khách vẫn chưa check-in.
--   Đơn vẫn chuyển 'completed' bình thường; chỉ khác là khách KHÔNG được đánh giá và app hiện ghi chú "Khách không đến sân".
--   Đơn cũ để 0 (không truy thu dữ liệu cũ). Chạy lại nhiều lần được. SAO LƯU DB TRƯỚC KHI CHẠY.
-- =====================================================================
SET NAMES utf8mb4;
USE db_sancaulong;

SET @s = (SELECT IF(COUNT(*) = 0,
  "ALTER TABLE DatSan ADD COLUMN KhongDenSan TINYINT(1) NOT NULL DEFAULT 0 COMMENT '1 = khách không check-in, hết giờ chơi (G16)' AFTER LyDoHuy",
  'DO 0')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'DatSan' AND COLUMN_NAME = 'KhongDenSan');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
