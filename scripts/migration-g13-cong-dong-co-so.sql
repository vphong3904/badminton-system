-- G13 · Task 2 Cộng đồng: bài tìm người gắn với CƠ SỞ (lấy vị trí theo cơ sở), tên sân, lý do đóng bài/nhóm.
-- Chạy trên DB đã có dữ liệu. DB import mới từ db_sancaulong.sql thì KHÔNG cần. SAO LƯU DB TRƯỚC KHI CHẠY.
-- Chạy MỘT lần (ADD COLUMN không có IF NOT EXISTS để chạy được cả MySQL lẫn MariaDB).
USE db_sancaulong;

ALTER TABLE BaiTimNguoi
  ADD COLUMN MaCoSo INT UNSIGNED NULL COMMENT 'cơ sở của buổi chơi; vị trí bài = vị trí cơ sở (CoSo.ViDo/KinhDo)' AFTER MaDatSan,
  ADD COLUMN TenSan VARCHAR(255) NULL COMMENT 'tên các sân (chữ hiển thị), vd "Sân 1, Sân 2"; lấy từ đơn đặt hoặc khách chọn' AFTER MaCoSo,
  ADD COLUMN LyDoDong VARCHAR(20) NULL COMMENT 'chủ bài đóng: du_nguoi | huy_bo' AFTER TenSan,
  ADD CONSTRAINT FK_BaiTimNguoi_CoSo FOREIGN KEY (MaCoSo) REFERENCES CoSo(MaCoSo),
  ADD KEY IDX_BaiTimNguoi_CoSo (MaCoSo);

-- Bài cũ có liên kết đơn: suy ra cơ sở + tên sân từ đơn.
UPDATE BaiTimNguoi b
  JOIN DatSan d ON d.MaDatSan = b.MaDatSan
  JOIN San s ON s.MaSan = d.MaSan
   SET b.MaCoSo = s.MaCoSo, b.TenSan = s.TenSan
 WHERE b.MaCoSo IS NULL;

ALTER TABLE DoiNhom
  ADD COLUMN LyDoDong VARCHAR(20) NULL COMMENT 'trưởng nhóm giải tán: du_nguoi | huy_bo' AFTER NgayGo;
