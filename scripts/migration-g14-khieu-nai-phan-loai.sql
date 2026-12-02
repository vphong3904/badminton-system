-- =====================================================================
-- MIGRATION G14 — Phân loại khiếu nại (db_sancaulong)
--   Thêm KhieuNai.PhanLoai: cham_duyet | chua_hoan_tien | tu_choi_thanh_toan | tu_choi_hoan_tien | khac
--   Dòng cũ để NULL: API tự suy ra từ Loai / trạng thái đơn (COALESCE) nên không cần cập nhật dữ liệu cũ.
-- Chạy lại nhiều lần được. SAO LƯU DB TRƯỚC KHI CHẠY.
-- =====================================================================
SET NAMES utf8mb4;
USE db_sancaulong;

SET @s = (SELECT IF(COUNT(*) = 0,
  "ALTER TABLE KhieuNai ADD COLUMN PhanLoai VARCHAR(30) NULL COMMENT 'cham_duyet | chua_hoan_tien | tu_choi_thanh_toan | tu_choi_hoan_tien | khac' AFTER Loai",
  'DO 0')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'KhieuNai' AND COLUMN_NAME = 'PhanLoai');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
