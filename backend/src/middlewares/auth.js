const jwt = require('jsonwebtoken');
const cauHinh = require('../config/env');
const { pool } = require('../config/db');
const AppError = require('../utils/AppError');
const xuLyBatDongBo = require('../utils/asyncHandler');
const { thongBaoTheoTrangThai, MA_LOI_THEO_TRANG_THAI } = require('../utils/hoSoChuSan');
const { thongBaoTaiKhoanBiKhoa, MA_LOI_BI_KHOA } = require('../utils/taiKhoanBiKhoa');

// Xác thực chuỗi JWT → bản ghi người dùng (kiểm tồn tại + không bị khóa). Dùng chung cho REST và Socket.IO.
// Trả { nguoiDung, thongTinToken } (thongTinToken.exp = hạn token, giây).
async function xacThucToken(token) {
  let thongTinToken;
  try {
    thongTinToken = jwt.verify(token, cauHinh.khoaBiMat);
  } catch {
    throw AppError.chuaDangNhap('Token không hợp lệ hoặc đã hết hạn');
  }
  const [[nguoiDung]] = await pool.query(
    `SELECT MaNguoiDung AS maNguoiDung, VaiTro AS vaiTro, TrangThai AS trangThai, LyDoKhoa AS lyDoKhoa
     FROM NguoiDung WHERE MaNguoiDung = ?`,
    [thongTinToken.sub]);
  if (!nguoiDung) throw AppError.chuaDangNhap('Tài khoản không tồn tại');
  if (nguoiDung.trangThai === 'locked') {
    throw new AppError(403, thongBaoTaiKhoanBiKhoa(nguoiDung.lyDoKhoa), MA_LOI_BI_KHOA);
  }
  return { nguoiDung, thongTinToken };
}

const xacThucNguoiDung = xuLyBatDongBo(async (yeuCau, _phanHoi, goiTiep) => {
  const ketQuaUyQuyen = /^Bearer\s+(.+)$/i.exec(yeuCau.headers.authorization || '');
  if (!ketQuaUyQuyen) throw AppError.chuaDangNhap();
  const { nguoiDung } = await xacThucToken(ketQuaUyQuyen[1]);
  yeuCau.nguoiDung = nguoiDung;
  goiTiep();
});

// Xác thực TÙY CHỌN cho các API công khai (khách chưa đăng nhập vẫn xem được).
// - Không có header Authorization → bỏ qua, yeuCau.nguoiDung = undefined.
// - Có token hợp lệ → gắn yeuCau.nguoiDung để API trả thêm thông tin riêng (vd: vai trò của tôi trong nhóm).
// - Token sai/hết hạn/tài khoản bị khóa → coi như khách (không trả 401 để người xem công khai không bị đẩy ra đăng nhập).
// Lỗi hệ thống (vd: mất kết nối DB) vẫn được ném ra như bình thường.
const xacThucTuyChon = xuLyBatDongBo(async (yeuCau, _phanHoi, goiTiep) => {
  const ketQuaUyQuyen = /^Bearer\s+(.+)$/i.exec(yeuCau.headers.authorization || '');
  if (ketQuaUyQuyen) {
    try {
      const { nguoiDung } = await xacThucToken(ketQuaUyQuyen[1]);
      yeuCau.nguoiDung = nguoiDung;
    } catch (loi) {
      if (!(loi instanceof AppError)) throw loi;
    }
  }
  goiTiep();
});

const kiemTraVaiTro = (...cacVaiTro) => (yeuCau, _phanHoi, goiTiep) =>
  cacVaiTro.includes(yeuCau.nguoiDung?.vaiTro)
    ? goiTiep()
    : goiTiep(AppError.khongDuQuyen());

const kiemTraChuSanDaDuyet = xuLyBatDongBo(async (yeuCau, _phanHoi, goiTiep) => {
  const [[hoSo]] = await pool.query(
    `SELECT TrangThaiDuyet AS trangThaiDuyet, LyDoTuChoi AS lyDoTuChoi
     FROM HoSoChuSan WHERE MaNguoiDung = ?`,
    [yeuCau.nguoiDung.maNguoiDung]);
  if (!hoSo) throw AppError.khongDuQuyen('Tài khoản chủ sân chưa có hồ sơ');
  if (hoSo.trangThaiDuyet !== 'approved') {
    // 403 kèm mã riêng (OWNER_PENDING / OWNER_REJECTED) để web hiện đúng màn thông báo.
    throw new AppError(
      403,
      thongBaoTheoTrangThai(hoSo.trangThaiDuyet, hoSo.lyDoTuChoi),
      MA_LOI_THEO_TRANG_THAI[hoSo.trangThaiDuyet] || 'FORBIDDEN');
  }
  goiTiep();
});

module.exports = { xacThucToken, xacThucNguoiDung, xacThucTuyChon, kiemTraVaiTro, kiemTraChuSanDaDuyet };
