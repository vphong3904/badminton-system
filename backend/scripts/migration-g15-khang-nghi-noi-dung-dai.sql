-- =====================================================================
-- MIGRATION G15 — Kháng nghị: nội dung dài tới 3000 ký tự, ảnh bằng chứng 0–5 (không bắt buộc)
--   KhangNghi.NoiDung: VARCHAR(1000) → VARCHAR(3000). Cột BangChung (JSON mảng ảnh) giữ nguyên, đủ chỗ cho 5 ảnh.
-- Chạy lại nhiều lần được. SAO LƯU DB TRƯỚC KHI CHẠY.
-- =====================================================================
SET NAMES utf8mb4;
USE db_sancaulong;

ALTER TABLE KhangNghi MODIFY COLUMN NoiDung VARCHAR(3000) NOT NULL;
ALTER TABLE KhangNghi MODIFY COLUMN BangChung VARCHAR(1500) NULL
  COMMENT 'JSON mảng đường dẫn 0–5 ảnh bằng chứng chủ sân đính kèm khi kháng nghị (không bắt buộc)';
