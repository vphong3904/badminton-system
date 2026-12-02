const mysql = require('mysql2/promise');
const cauHinh = require('./env');

const pool = mysql.createPool({
  host: cauHinh.coSoDuLieu.mayChu,
  port: cauHinh.coSoDuLieu.cong,
  user: cauHinh.coSoDuLieu.nguoiDung,
  password: cauHinh.coSoDuLieu.matKhau,
  database: cauHinh.coSoDuLieu.ten,

  // SSL/TLS cho TiDB Cloud
  // ssl: {
  //   minVersion: 'TLSv1.2',
  // },

  waitForConnections: true,
  connectionLimit: 10,
  timezone: '+07:00',
  dateStrings: true,
  decimalNumbers: true,
  namedPlaceholders: true,
});

// Đặt múi giờ PHIÊN cho MỌI kết nối MySQL = giờ Việt Nam.
// Tuỳ chọn `timezone` ở trên CHỈ ảnh hưởng cách mysql2 đổi Date của JavaScript, KHÔNG đổi NOW() trong MySQL.
// VPS thường để MySQL theo UTC → NOW() chậm 7 giờ so với giờ chơi (NgayChoi/GioBatDau lưu theo giờ VN)
// → check-in báo "Chưa đến giờ" và các hạn (giữ chỗ, hoàn tiền...) bị lệch. Phải SET time_zone cho từng kết nối.
pool.pool.on('connection', (ketNoiLoi) => {
  ketNoiLoi.query("SET time_zone = '+07:00'");
});

async function thucHienGiaoDich(hamThucThi) {
  const ketNoi = await pool.getConnection();

  try {
    await ketNoi.beginTransaction();

    const ketQua = await hamThucThi(ketNoi);

    await ketNoi.commit();
    return ketQua;
  } catch (loi) {
    await ketNoi.rollback();
    throw loi;
  } finally {
    ketNoi.release();
  }
}

module.exports = { pool, thucHienGiaoDich };