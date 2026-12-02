const { thucHienGiaoDich } = require('../config/db');
const cauHinh = require('../config/env');
const { guiThongBao } = require('../services/notificationService');
const { phatNhieuCapNhatDatSan } = require('../realtime/datSan');

// Job nền: đơn đã xác nhận (confirmed) hoặc đã check-in mà qua giờ kết thúc của khung đã đặt → completed.
// G16: đơn app còn `confirmed` (khách KHÔNG check-in) vẫn completed nhưng gắn KhongDenSan=1 + báo khách "không đến sân" (không được đánh giá);
// đơn đã check-in thì nhắc khách đánh giá như cũ.
// Các lệnh cập nhật "lười" trong customerService.hetHanDatSan vẫn giữ làm phương án dự phòng.
const SO_DON_TOI_DA_MOI_LAN = 200;

let dangChay = false;

// Một lần quét, trong MỘT giao dịch. `FOR UPDATE` (chỉ khoá dòng DatSan; không dùng `OF`/`SKIP LOCKED` vì MariaDB không hỗ trợ)
// để hai tiến trình không giẫm lên nhau; câu UPDATE bên dưới còn kiểm lại `TrangThai IN ('confirmed','checked_in')`.
async function chayMotLan() {
  const ketQua = await thucHienGiaoDich(async (ketNoi) => {
    const [cacDon] = await ketNoi.query(
      `SELECT d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.MaKhachHang AS maKhachHang, d.Nguon AS nguon,
         d.MaLichCoDinh AS maLichCoDinh, d.TrangThai AS trangThaiCu, d.NgayChoi AS ngay,
         d.GioBatDau AS gioBatDau, d.GioKetThuc AS gioKetThuc,
         (SELECT cs.TenCoSo FROM San s JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo WHERE s.MaSan=d.MaSan) AS tenCoSo
       FROM DatSan d
       WHERE d.TrangThai IN ('confirmed','checked_in') AND TIMESTAMP(d.NgayChoi, d.GioKetThuc)<=NOW()
       ORDER BY d.MaDatSan LIMIT ?
       FOR UPDATE`,
      [SO_DON_TOI_DA_MOI_LAN]);
    if (!cacDon.length) return { soDonHoanThanh: 0, soThongBao: 0, cacMaDatSan: [] };

    // KhongDenSan PHẢI đứng trước TrangThai: MySQL/MariaDB gán từ trái sang phải, đặt sau thì TrangThai đã thành 'completed'.
    await ketNoi.query(
      `UPDATE DatSan SET KhongDenSan = IF(TrangThai='confirmed' AND Nguon='app', 1, 0), TrangThai='completed'
       WHERE TrangThai IN ('confirmed','checked_in') AND MaDatSan IN (${cacDon.map(() => '?').join(',')})`,
      cacDon.map((don) => don.maDatSan));

    // Nhắc đánh giá: chỉ đơn đặt qua app có khách. Lịch cố định chỉ nhắc 1 lần mỗi lịch (khớp quy tắc
    // "mỗi lịch cố định 1 đánh giá"): khoá chống trùng theo MaLichCoDinh, và chỉ nhắc buổi đầu trong lượt quét này.
    let soThongBao = 0;
    const lichDaNhac = new Set();
    for (const don of cacDon) {
      if (don.nguon !== 'app' || !don.maKhachHang) continue;
      // G16: không check-in → báo không đến sân, KHÔNG nhắc đánh giá.
      if (don.trangThaiCu === 'confirmed') continue;
      if (don.maLichCoDinh) {
        if (lichDaNhac.has(don.maLichCoDinh)) continue;
        lichDaNhac.add(don.maLichCoDinh);
      }
      await guiThongBao(ketNoi, {
        maNguoiDung: don.maKhachHang,
        loai: 'review_reminder',
        tieuDe: 'Bạn đã chơi xong, hãy đánh giá sân',
        noiDung: `Đơn ${don.maDon} tại ${don.tenCoSo} đã hoàn thành. Hãy chấm sao và nhận xét để giúp người chơi khác chọn sân.`,
        loaiThamChieu: 'booking',
        maThamChieu: don.maDatSan,
        khoa: don.maLichCoDinh
          ? `review_reminder:lich:${don.maLichCoDinh}`
          : `review_reminder:${don.maDatSan}`,
      });
      soThongBao += 1;
    }
    return { soDonHoanThanh: cacDon.length, soThongBao, cacMaDatSan: cacDon.map(x => Number(x.maDatSan)) };
  });
  await phatNhieuCapNhatDatSan(ketQua.cacMaDatSan);
  const soBaoKhongDen = await baoKhachKhongDenSan();
  const { cacMaDatSan, ...congKhai } = ketQua;
  return { ...congKhai, soBaoKhongDen };
}

// G16: báo khách "không đến sân" cho mọi đơn app đã completed + KhongDenSan=1 trong 3 ngày gần đây.
// Quét riêng (không gắn với lượt chuyển trạng thái) vì đơn cũng có thể được chuyển completed bởi các lệnh "lười"
// (customerService.hetHanDatSan, ownerReportService.capNhatDonDaHoanTat). Khoá chống trùng `no_show:<maDatSan>` nên quét lại không báo lặp.
async function baoKhachKhongDenSan() {
  return thucHienGiaoDich(async (ketNoi) => {
    const [cacDon] = await ketNoi.query(
      `SELECT d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.MaKhachHang AS maKhachHang,
         DATE_FORMAT(d.NgayChoi, '%d/%m/%Y') AS ngay, TIME_FORMAT(d.GioBatDau, '%H:%i') AS gioBatDau,
         TIME_FORMAT(d.GioKetThuc, '%H:%i') AS gioKetThuc,
         (SELECT cs.TenCoSo FROM San s JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo WHERE s.MaSan=d.MaSan) AS tenCoSo
       FROM DatSan d
       WHERE d.TrangThai='completed' AND d.KhongDenSan=1 AND d.Nguon='app' AND d.MaKhachHang IS NOT NULL
         AND d.NgayChoi >= CURDATE() - INTERVAL 3 DAY
       ORDER BY d.MaDatSan LIMIT ?`,
      [SO_DON_TOI_DA_MOI_LAN]);
    for (const don of cacDon) {
      await guiThongBao(ketNoi, {
        maNguoiDung: don.maKhachHang,
        loai: 'system',
        tieuDe: 'Bạn không đến sân',
        noiDung: `Đơn ${don.maDon} tại ${don.tenCoSo} (${don.gioBatDau}–${don.gioKetThuc} ngày ${don.ngay}) đã hoàn thành nhưng bạn không check-in nên được ghi nhận là không đến sân. `
          + 'Đơn này không thể đánh giá.',
        loaiThamChieu: 'booking',
        maThamChieu: don.maDatSan,
        khoa: `no_show:${don.maDatSan}`,
      });
    }
    return cacDon.length;
  });
}

// Chạy định kỳ bằng setInterval (mặc định 5 phút, đổi bằng JOB_HOAN_THANH_PHUT). Không chạy khi NODE_ENV=test.
// `.unref()` để job không giữ process sống. Lỗi 1 lượt chỉ log, không làm sập server.
function batDauJob() {
  if (cauHinh.moiTruong === 'test') return null;
  const chuKyMs = cauHinh.jobHoanThanhPhut * 60 * 1000;
  const luot = async () => {
    if (dangChay) return; // lượt trước chưa xong → bỏ qua, tránh chồng lượt
    dangChay = true;
    try {
      const ketQua = await chayMotLan();
      if (ketQua.soDonHoanThanh) {
        console.log(`[job-hoan-thanh] ${ketQua.soDonHoanThanh} đơn → completed, ${ketQua.soThongBao} thông báo nhắc đánh giá, ${ketQua.soBaoKhongDen} đơn khách không đến sân`);
      }
    } catch (loi) {
      console.error('[job-hoan-thanh] Lỗi:', loi.message);
    } finally {
      dangChay = false;
    }
  };
  const hen = setInterval(luot, chuKyMs);
  hen.unref();
  luot(); // quét ngay khi khởi động để dọn đơn tồn đọng
  return hen;
}

module.exports = { chayMotLan, batDauJob, baoKhachKhongDenSan };
