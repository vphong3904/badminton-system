const { pool } = require('../config/db');
const AppError = require('../utils/AppError');
const { phatChoPhong, phatChoNguoiDung } = require('../realtime/phat');

const CUA_SO_MS = 60_000;
const GIOI_HAN_TIN = 20;
const demTheoNguoiDung = new Map();

function kiemTraMa(ma, ten = 'Mã phòng') {
  const n = Number(ma);
  if (!Number.isSafeInteger(n) || n <= 0) throw AppError.duLieuKhongHopLe(`${ten} không hợp lệ`);
  return n;
}

async function layQuyenPhong(ketNoi, maPhong, maNguoiDung) {
  const [[phong]] = await ketNoi.query(
    `SELECT p.MaPhong AS maPhong, p.Loai AS loai, p.TrangThai AS trangThaiPhong,
       tv.TrangThai AS trangThaiThanhVien, tv.VaiTro AS vaiTro
     FROM PhongChat p
     JOIN ThanhVienPhong tv ON tv.MaPhong=p.MaPhong AND tv.MaNguoiDung=?
     WHERE p.MaPhong=?`,
    [maNguoiDung, maPhong]);
  if (!phong || phong.trangThaiThanhVien === 'removed' || phong.trangThaiThanhVien === 'left') {
    throw AppError.khongDuQuyen('Bạn không còn quyền truy cập phòng chat này');
  }
  return phong;
}

function kiemTraGioiHan(maNguoiDung) {
  const now = Date.now();
  const muc = demTheoNguoiDung.get(maNguoiDung);
  if (!muc || now - muc.batDau >= CUA_SO_MS) {
    demTheoNguoiDung.set(maNguoiDung, { batDau: now, soTin: 1 });
    return;
  }
  if (muc.soTin >= GIOI_HAN_TIN) {
    const conLai = Math.max(1, Math.ceil((CUA_SO_MS - (now - muc.batDau)) / 1000));
    throw new AppError(429, `Bạn gửi quá nhanh. Vui lòng thử lại sau ${conLai} giây.`, 'RATE_LIMITED');
  }
  muc.soTin += 1;
}

const DO_DAI_XEM_TRUOC = 80;

// G18.B: báo `chat:co-tin-moi` tới user:{id} của mọi thành viên active TRỪ người gửi, để người đang ở danh sách
// Trò chuyện / màn khác (chưa `chat:vao` phòng) vẫn nhận. Tên sự kiện riêng để người đang trong phòng không nhận đôi
// (họ đã có `chat:tin-moi`). Gọi SAU commit; mọi lỗi chỉ ghi log, không làm hỏng việc gửi tin.
async function baoTinMoiChoThanhVien(tin) {
  try {
    const [thanhVien] = await pool.query(
      `SELECT MaNguoiDung AS maNguoiDung FROM ThanhVienPhong
       WHERE MaPhong=? AND TrangThai='active' AND MaNguoiDung<>?`,
      [tin.maPhong, tin.maNguoiGui]);
    if (thanhVien.length === 0) return;
    const [[phong]] = await pool.query(
      `SELECT COALESCE(b.TieuDe, d.TenNhom, 'Cuộc trò chuyện') AS tieuDe
       FROM PhongChat p
       LEFT JOIN BaiTimNguoi b ON b.MaPhong=p.MaPhong
       LEFT JOIN DoiNhom d ON d.MaPhong=p.MaPhong
       WHERE p.MaPhong=?`, [tin.maPhong]);
    const kyTu = Array.from(String(tin.noiDung ?? ''));
    const noiDung = kyTu.length > DO_DAI_XEM_TRUOC ? `${kyTu.slice(0, DO_DAI_XEM_TRUOC).join('')}…` : kyTu.join('');
    const duLieu = {
      maPhong: tin.maPhong, maTin: tin.maTin, maNguoiGui: tin.maNguoiGui,
      tenNguoiGui: tin.tenNguoiGui, tieuDe: phong?.tieuDe ?? 'Cuộc trò chuyện', noiDung,
    };
    for (const { maNguoiDung } of thanhVien) phatChoNguoiDung(maNguoiDung, 'chat:co-tin-moi', duLieu);
  } catch (loi) {
    console.error('[chat] báo tin mới cho thành viên lỗi:', loi.message);
  }
}

async function guiTinNhan({ maPhong: maPhongRaw, maNguoiGui, noiDung }) {
  const maPhong = kiemTraMa(maPhongRaw);
  const nguoiGui = kiemTraMa(maNguoiGui, 'Mã người dùng');
  const noiDungSach = String(noiDung ?? '').trim();
  if (!noiDungSach || Array.from(noiDungSach).length > 1000) {
    throw AppError.duLieuKhongHopLe('Tin nhắn phải có từ 1 đến 1000 ký tự');
  }

  const ketNoi = await pool.getConnection();
  try {
    await ketNoi.beginTransaction();
    const phong = await layQuyenPhong(ketNoi, maPhong, nguoiGui);
    if (phong.trangThaiPhong !== 'open' || phong.trangThaiThanhVien !== 'active') {
      throw AppError.khongDuQuyen('Phòng chat hiện chỉ cho phép xem, không thể gửi tin nhắn');
    }
    kiemTraGioiHan(nguoiGui);
    const [ketQua] = await ketNoi.query(
      'INSERT INTO TinNhan (MaPhong, MaNguoiGui, NoiDung) VALUES (?,?,?)',
      [maPhong, nguoiGui, noiDungSach]);
    const [[tin]] = await ketNoi.query(
      `SELECT t.MaTin AS maTin, t.MaPhong AS maPhong, t.MaNguoiGui AS maNguoiGui,
        nd.HoTen AS tenNguoiGui, nd.AnhDaiDien AS anhDaiDien,
        t.NoiDung AS noiDung, t.NgayTao AS ngayTao
       FROM TinNhan t JOIN NguoiDung nd ON nd.MaNguoiDung=t.MaNguoiGui
       WHERE t.MaTin=?`, [ketQua.insertId]);
    await ketNoi.commit();
    phatChoPhong(maPhong, 'chat:tin-moi', tin);
    await baoTinMoiChoThanhVien(tin);
    return tin;
  } catch (loi) {
    try { await ketNoi.rollback(); } catch {}
    throw loi;
  } finally {
    ketNoi.release();
  }
}

async function kiemTraQuyenDoc(maPhongRaw, maNguoiDung) {
  const maPhong = kiemTraMa(maPhongRaw);
  const phong = await layQuyenPhong(pool, maPhong, maNguoiDung);
  return { maPhong, phong };
}

async function lietKeTinNhan(maNguoiDung, maPhongRaw, { truocMaTin, sauMaTin } = {}) {
  const { maPhong } = await kiemTraQuyenDoc(maPhongRaw, maNguoiDung);
  if (truocMaTin != null && sauMaTin != null) {
    throw AppError.duLieuKhongHopLe('Chỉ được truyền truocMaTin hoặc sauMaTin');
  }
  const dieuKien = ['MaPhong=?'];
  const thamSo = [maPhong];
  if (truocMaTin != null) {
    const cursor = kiemTraMa(truocMaTin, 'truocMaTin');
    dieuKien.push('MaTin < ?'); thamSo.push(cursor);
  } else if (sauMaTin != null) {
    const cursor = kiemTraMa(sauMaTin, 'sauMaTin');
    dieuKien.push('MaTin > ?'); thamSo.push(cursor);
  }
  const [cacTin] = await pool.query(
    `SELECT t.MaTin AS maTin, t.MaPhong AS maPhong, t.MaNguoiGui AS maNguoiGui,
      nd.HoTen AS tenNguoiGui, nd.AnhDaiDien AS anhDaiDien,
      t.NoiDung AS noiDung, t.NgayTao AS ngayTao
     FROM TinNhan t JOIN NguoiDung nd ON nd.MaNguoiDung=t.MaNguoiGui
     WHERE ${dieuKien.join(' AND ')}
     ORDER BY t.MaTin ${sauMaTin != null ? 'ASC' : 'DESC'} LIMIT 50`,
    thamSo);
  return { tinNhan: sauMaTin != null ? cacTin : cacTin.reverse(), gioiHan: 50 };
}

async function lietKeThanhVien(maNguoiDung, maPhongRaw) {
  const { maPhong, phong } = await kiemTraQuyenDoc(maPhongRaw, maNguoiDung);
  const [thanhVien] = await pool.query(
    `SELECT tv.MaNguoiDung AS maNguoiDung, nd.HoTen AS hoTen,
      nd.AnhDaiDien AS anhDaiDien, tv.VaiTro AS vaiTro,
      tv.TrangThai AS trangThai, tv.NgayVao AS ngayVao
     FROM ThanhVienPhong tv JOIN NguoiDung nd ON nd.MaNguoiDung=tv.MaNguoiDung
     WHERE tv.MaPhong=? AND tv.TrangThai='active'
     ORDER BY (tv.VaiTro='owner') DESC, tv.NgayVao ASC`,
    [maPhong]);
  return { maPhong, trangThaiPhong: phong.trangThaiPhong, thanhVien };
}

async function lietKePhongCuaToi(maNguoiDung) {
  const uid = kiemTraMa(maNguoiDung, 'Mã người dùng');
  const [phong] = await pool.query(
    `SELECT p.MaPhong AS maPhong, p.Loai AS loai,
       COALESCE(b.TieuDe, d.TenNhom, 'Cuộc trò chuyện') AS tieuDe,
       COALESCE(b.MaBai, d.MaDoi) AS maNoiDung,
       CASE WHEN p.Loai='player_post' THEN 'player_post' ELSE 'team' END AS loaiNoiDung,
       p.TrangThai AS trangThaiPhong,
       (SELECT t.NoiDung FROM TinNhan t WHERE t.MaPhong=p.MaPhong ORDER BY t.MaTin DESC LIMIT 1) AS tinNhanCuoi,
       (SELECT t.NgayTao FROM TinNhan t WHERE t.MaPhong=p.MaPhong ORDER BY t.MaTin DESC LIMIT 1) AS ngayTinCuoi,
       (SELECT COUNT(*) FROM ThanhVienPhong tv2 WHERE tv2.MaPhong=p.MaPhong AND tv2.TrangThai='active') AS soThanhVien,
       (SELECT COUNT(*) FROM TinNhan tc WHERE tc.MaPhong=p.MaPhong AND tc.MaTin > tv.MaTinDaDoc
          AND tc.NgayTao >= tv.NgayVao AND tc.MaNguoiGui <> tv.MaNguoiDung) AS soTinChuaDoc
     FROM ThanhVienPhong tv
     JOIN PhongChat p ON p.MaPhong=tv.MaPhong
     LEFT JOIN BaiTimNguoi b ON b.MaPhong=p.MaPhong
     LEFT JOIN DoiNhom d ON d.MaPhong=p.MaPhong
     WHERE tv.MaNguoiDung=? AND tv.TrangThai='active'
       AND p.Loai IN ('player_post','team')
       AND ((p.Loai='player_post' AND b.MaBai IS NOT NULL AND b.TrangThai NOT IN ('removed','hidden'))
         OR (p.Loai='team' AND d.MaDoi IS NOT NULL AND d.TrangThai NOT IN ('removed','hidden')))
     ORDER BY COALESCE((SELECT MAX(t.NgayTao) FROM TinNhan t WHERE t.MaPhong=p.MaPhong), p.NgayTao) DESC`,
    [uid]);
  return { phongChat: phong };
}

// Số tin chưa đọc của một người trong một phòng (G18): tin mới hơn mốc đã đọc, sau lúc vào phòng, không phải của mình.
async function demTinChuaDoc(ketNoi, maPhong, maNguoiDung) {
  const [[hang]] = await ketNoi.query(
    `SELECT tv.MaTinDaDoc AS maTinDaDoc,
       (SELECT COUNT(*) FROM TinNhan t WHERE t.MaPhong=tv.MaPhong AND t.MaTin > tv.MaTinDaDoc
          AND t.NgayTao >= tv.NgayVao AND t.MaNguoiGui <> tv.MaNguoiDung) AS soTinChuaDoc
     FROM ThanhVienPhong tv WHERE tv.MaPhong=? AND tv.MaNguoiDung=?`,
    [maPhong, maNguoiDung]);
  return { maTinDaDoc: Number(hang?.maTinDaDoc ?? 0), soTinChuaDoc: Number(hang?.soTinChuaDoc ?? 0) };
}

// Đánh dấu đã đọc đến `maTin` (không truyền = tin mới nhất của phòng). Không bao giờ lùi mốc đã đọc (G18).
async function danhDauDaDoc(maNguoiDung, maPhongRaw, maTinRaw) {
  const uid = kiemTraMa(maNguoiDung, 'Mã người dùng');
  const maPhong = kiemTraMa(maPhongRaw);
  const maTinYeuCau = maTinRaw == null || maTinRaw === '' ? null : kiemTraMa(maTinRaw, 'maTin');
  await layQuyenPhong(pool, maPhong, uid);

  const [[moiNhat]] = await pool.query('SELECT COALESCE(MAX(MaTin),0) AS maTin FROM TinNhan WHERE MaPhong=?', [maPhong]);
  // Chặn đánh dấu vượt quá tin hiện có (tránh "đã đọc" trước cả tin chưa gửi).
  const mucDich = maTinYeuCau == null ? Number(moiNhat.maTin) : Math.min(maTinYeuCau, Number(moiNhat.maTin));
  await pool.query(
    'UPDATE ThanhVienPhong SET MaTinDaDoc=GREATEST(MaTinDaDoc, ?) WHERE MaPhong=? AND MaNguoiDung=?',
    [mucDich, maPhong, uid]);

  const { maTinDaDoc, soTinChuaDoc } = await demTinChuaDoc(pool, maPhong, uid);
  const ketQua = { maPhong, maTinDaDoc, soTinChuaDoc };
  // Báo các thiết bị khác của cùng người này tự cập nhật badge.
  phatChoNguoiDung(uid, 'chat:da-doc', ketQua);
  return ketQua;
}

module.exports = {
  danhDauDaDoc, demTinChuaDoc, guiTinNhan, lietKeTinNhan, lietKeThanhVien, lietKePhongCuaToi, kiemTraQuyenDoc,
  kiemTraMa, GIOI_HAN_TIN,
};
