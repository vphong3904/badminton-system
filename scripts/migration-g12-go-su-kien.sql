-- G12 · Gỡ tính năng Sự kiện (Task 1B).
-- Chạy 1 lần trên DB ĐÃ CÓ dữ liệu. DB import mới từ db_sancaulong.sql + db_sancaulong_data.sql thì KHÔNG cần.
-- NÊN SAO LƯU DB TRƯỚC KHI CHẠY: script xóa vĩnh viễn dữ liệu sự kiện.
--
-- Thứ tự bắt buộc:
--   0. Chặn nếu còn sự kiện sắp diễn ra hoặc khoản hoàn phí chưa xử lý xong (tránh mất tiền của khách).
--   1. Xóa KhoaSan có MaSuKien TRƯỚC khi bỏ cột, nếu không các sân đó bị khóa vĩnh viễn.
--   2. Bỏ bảng con rồi bảng cha.
--   3. Dọn ThongBao, CauHinhHeThong, BaoCaoViPham.
--
-- BaoCaoViPham: ENUM LoaiDoiTuong GIỮ 'event' và LyDo GIỮ 'slow_approval' làm di sản,
-- vì Gay.MaBaoCao còn tham chiếu các dòng cũ (lịch sử vi phạm của chủ sân). App/API không tạo mới.
USE db_sancaulong;

DELIMITER $$
DROP PROCEDURE IF EXISTS migration_g12_go_su_kien$$
CREATE PROCEDURE migration_g12_go_su_kien()
BEGIN
  DECLARE v_con_su_kien INT DEFAULT 0;
  DECLARE v_con_hoan    INT DEFAULT 0;
  DECLARE v_fk          VARCHAR(64) DEFAULT NULL;
  DECLARE v_idx         VARCHAR(64) DEFAULT NULL;

  -- 0. Kiểm tra chặn (chỉ khi bảng SuKien còn tồn tại, nghĩa là DB chưa gỡ)
  IF EXISTS (SELECT 1 FROM information_schema.TABLES
             WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'SuKien') THEN

    SELECT COUNT(*) INTO v_con_su_kien
      FROM SuKien
     WHERE TrangThai IN ('open','closed');

    IF v_con_su_kien > 0 THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'G12: con su kien open/closed. Huy hoac cho su kien ket thuc (khong con open/closed) truoc khi go.';
    END IF;

    IF EXISTS (SELECT 1 FROM information_schema.TABLES
               WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ThanhToanSuKien') THEN
      SELECT COUNT(*) INTO v_con_hoan
        FROM ThanhToanSuKien
       WHERE TrangThaiHoan = 'pending';
      IF v_con_hoan > 0 THEN
        SIGNAL SQLSTATE '45000'
          SET MESSAGE_TEXT = 'G12: con khoan hoan phi su kien chua xong. Xu ly xong truoc khi go.';
      END IF;
    END IF;

    -- 1. Giải phóng sân đang bị sự kiện giữ
    IF EXISTS (SELECT 1 FROM information_schema.COLUMNS
               WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'KhoaSan' AND COLUMN_NAME = 'MaSuKien') THEN
      DELETE FROM KhoaSan WHERE MaSuKien IS NOT NULL;

      SELECT CONSTRAINT_NAME INTO v_fk
        FROM information_schema.KEY_COLUMN_USAGE
       WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'KhoaSan'
         AND COLUMN_NAME = 'MaSuKien' AND REFERENCED_TABLE_NAME = 'SuKien'
       LIMIT 1;
      IF v_fk IS NOT NULL THEN
        SET @sql_fk = CONCAT('ALTER TABLE KhoaSan DROP FOREIGN KEY `', v_fk, '`');
        PREPARE s FROM @sql_fk; EXECUTE s; DEALLOCATE PREPARE s;
      END IF;

      SELECT INDEX_NAME INTO v_idx
        FROM information_schema.STATISTICS
       WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'KhoaSan'
         AND COLUMN_NAME = 'MaSuKien' AND INDEX_NAME <> 'PRIMARY'
       LIMIT 1;
      IF v_idx IS NOT NULL THEN
        SET @sql_idx = CONCAT('ALTER TABLE KhoaSan DROP INDEX `', v_idx, '`');
        PREPARE s FROM @sql_idx; EXECUTE s; DEALLOCATE PREPARE s;
      END IF;

      ALTER TABLE KhoaSan DROP COLUMN MaSuKien;
    END IF;
  END IF;
END$$
CALL migration_g12_go_su_kien()$$
DROP PROCEDURE migration_g12_go_su_kien$$
DELIMITER ;

-- 2. Bỏ bảng sự kiện (con trước, cha sau)
DROP TABLE IF EXISTS ChungTuSuKien;
DROP TABLE IF EXISTS ThanhToanSuKien;
DROP TABLE IF EXISTS DangKySuKien;
DROP TABLE IF EXISTS HangMucSuKien;
DROP TABLE IF EXISTS SuKien;

-- 3a. ThongBao: xóa thông báo sự kiện, bỏ tham chiếu event/registration rồi thu hẹp ENUM
DELETE FROM ThongBao WHERE Loai LIKE 'event\_%';
UPDATE ThongBao SET LoaiThamChieu = NULL, MaThamChieu = NULL
 WHERE LoaiThamChieu IN ('event','registration');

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
    COMMENT 'để app/web điều hướng khi bấm vào';

-- 3b. CauHinhHeThong: bỏ cấu hình sự kiện
DELETE FROM CauHinhHeThong WHERE KhoaCauHinh LIKE 'event\_%';

-- 3c. BaoCaoViPham: xóa báo cáo sự kiện KHÔNG được Gay tham chiếu; dòng được tham chiếu giữ lại làm di sản.
DELETE b FROM BaoCaoViPham b
 WHERE b.LoaiDoiTuong = 'event'
   AND NOT EXISTS (SELECT 1 FROM Gay g WHERE g.MaBaoCao = b.MaBaoCao);

ALTER TABLE BaoCaoViPham
  MODIFY LoaiDoiTuong ENUM('event','player_post','team') NOT NULL DEFAULT 'player_post';
