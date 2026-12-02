// Hoàn tiền dùng chung (G4). MỌI nơi cần hoàn tiền (khách hủy, chủ sân hủy, quá hạn xác nhận...) chỉ gọi các hàm ở đây.
// Nguồn sự thật = bảng HoanTien. Các cột hoàn cũ trong ThanhToan (TrangThaiHoanTien, SoTienHoan, *TaiKhoanHoan) được GHI ĐỒNG BỘ
// ở `dongBoThanhToan` để danh sách đơn / báo cáo doanh thu cũ vẫn đọc được.
//
// Vòng đời: waiting_info → processing → refunded (đóng; G17.E: bỏ nút khách "Đã nhận / Chưa nhận" — khách chưa nhận được tiền thì KHIẾU NẠI
//           lý do da_hoan_chua_nhan; Admin chấp nhận → refunded quay lại processing với hạn mới). `received`/`not_received` chỉ còn ở dữ liệu cũ.
//           processing/not_received: nhắc theo mốc trước HanHoan (refund_expiring; G17.F: bộ mốc dài 48h/24h/12h/6h/60'/30'/10', mốc ≤ 60' = khẩn); qua HanHoan + refund_overdue_grace_minutes → escalated NGAY (G9.C5).
//           (refund_grace_hours chỉ còn dùng làm hạn mới khi Admin chấp nhận khiếu nại hoàn tiền.)
//           processing/waiting_info → declined: chủ sân từ chối hoàn khoản của đơn tự hủy quá hạn duyệt (G11.J12), lý do bắt buộc; khách
//           khiếu nại → Admin chấp nhận thì quay lại processing (hạn mới = refund_grace_hours), bác thì giữ declined (chốt). Khoản hoàn
//           sinh từ khiếu nại bị thu hồi gậy mà chưa chuyển cũng chuyển declined (G11.K4).
//           Hạn HanHoan theo HoanTien.Loai, tính PHÚT (G9.C2, đổi ở G17 YC-1): cancel 2880' (48 giờ), owner_cancel/closure/incident 30',
//           overpay theo hạn khách hủy (48 giờ), late_proof Admin xử lý. Riêng khoản do HỆ THỐNG TỰ HỦY (quá hạn duyệt) vẫn loại owner_cancel
//           nhưng dùng khoá hạn riêng `refund_deadline_minutes_auto_cancel` = 1440' (24 giờ) qua tham số `khoaHan: 'auto_cancel'`.
// Chứng từ hoàn = ẢNH chuyển khoản (bắt buộc), không dùng mã giao dịch. Hệ thống không giữ/chuyển/hoàn tiền thay chủ sân:
// Admin cũng chỉ được đánh dấu "đã hoàn" khi có ảnh chứng từ.
const fs = require('fs/promises');
const AppError = require('../utils/AppError');
const { layCauHinhSo, layCauHinhDanhSach } = require('./cauHinhService');
const { chonMocNhac } = require('../utils/mocNhac');
const nhatKy = require('./nhatKyService');
const { guiThongBao, guiChoQuanTri, dinhDangTien } = require('./notificationService');
const { layDuongDanTep, laAnhThat } = require('../middlewares/upload');
const { LY_DO_HUY_QUA_HAN_DUYET } = require('../utils/trangThaiDon');

const LOAI = ['cancel', 'owner_cancel', 'closure', 'incident', 'overpay', 'late_proof'];
// Còn việc phải làm phía người chuyển tiền (chủ sân/Admin).
const TRANG_THAI_CHO_HOAN = ['processing', 'not_received', 'escalated'];
// G9.C2: hạn hoàn tính bằng PHÚT (để hạn 30 phút không bị làm tròn thành giờ).
const HAN_KHACH_HUY_MAC_DINH_PHUT = 2880; // 48 giờ (G17 YC-1; trước đó 3 ngày)
const HAN_TU_HUY_MAC_DINH_PHUT = 1440; // 24 giờ: hệ thống tự hủy do chủ sân không duyệt kịp (G17 YC-1)
const HAN_CHU_SAN_HUY_MAC_DINH_PHUT = 30;
const HAN_LATE_PROOF_PHUT = 24 * 60; // late_proof do Admin xử lý (giữ nguyên 24 giờ như cũ), khoản waiting_info nên job không đụng tới
// Loại hoàn → khoá cấu hình hạn (phút). overpay: TẠM dùng hạn khách hủy (48 giờ) (điểm mở §8.1 kế hoạch G9 / Q26 G17).
const KHOA_HAN_THEO_LOAI = {
  cancel: ['refund_deadline_minutes_customer_cancel', HAN_KHACH_HUY_MAC_DINH_PHUT],
  overpay: ['refund_deadline_minutes_customer_cancel', HAN_KHACH_HUY_MAC_DINH_PHUT],
  owner_cancel: ['refund_deadline_minutes_owner_cancel', HAN_CHU_SAN_HUY_MAC_DINH_PHUT],
  closure: ['refund_deadline_minutes_owner_cancel', HAN_CHU_SAN_HUY_MAC_DINH_PHUT],
  incident: ['refund_deadline_minutes_owner_cancel', HAN_CHU_SAN_HUY_MAC_DINH_PHUT],
};

// Khoá hạn riêng theo ngữ cảnh tạo khoản (không thêm ENUM Loai): 'auto_cancel' = hệ thống tự hủy do quá hạn duyệt.
const KHOA_HAN_THEO_NGU_CANH = {
  auto_cancel: ['refund_deadline_minutes_auto_cancel', HAN_TU_HUY_MAC_DINH_PHUT],
};

// Hạn hoàn (phút kể từ lúc tạo khoản hoàn) theo HoanTien.Loai; `khoaHan` (tuỳ chọn) ghi đè theo ngữ cảnh (vd 'auto_cancel').
async function layHanHoanPhut(ketNoi, loai, khoaHan = null) {
  const cauHinh = (khoaHan && KHOA_HAN_THEO_NGU_CANH[khoaHan]) || KHOA_HAN_THEO_LOAI[loai];
  return cauHinh ? layCauHinhSo(ketNoi, cauHinh[0], cauHinh[1]) : HAN_LATE_PROOF_PHUT;
}

// 30 → "30 phút", 90 → "90 phút", 360 → "6 giờ", 1440 → "24 giờ", 2880 → "48 giờ", 4320 → "72 giờ", 5760 → "4 ngày" (G17 YC-1):
// bội của 60 và ≤ 72 giờ → "N giờ"; bội của 1440 và > 72 giờ → "N ngày"; còn lại "N phút".
function dinhDangThoiGianPhut(phut) {
  const so = Math.round(Number(phut) || 0);
  if (so >= 60 && so % 60 === 0 && so <= 72 * 60) return `${so / 60} giờ`;
  if (so > 72 * 60 && so % 1440 === 0) return `${so / 1440} ngày`;
  return `${so} phút`;
}

// Mốc nhắc ≤ 60 phút còn lại = mức KHẨN (G17.F3): tiêu đề/nội dung ghi "sắp hết hạn".
const MOC_KHAN_PHUT = 60;

// Thời gian còn lại để đưa vào thông báo (G17.F3): dưới 60 phút và các bội số "tròn" dùng `dinhDangThoiGianPhut`
// (30 → "30 phút", 1440 → "24 giờ"); số lẻ ≥ 60 phút (job đến trễ, vd 1395) → "23 giờ 15 phút" thay vì "1395 phút".
function dinhDangConLai(phut) {
  const so = Math.max(Math.round(Number(phut) || 0), 1);
  if (so < 60 || so % 60 === 0) return dinhDangThoiGianPhut(so);
  if (so <= 72 * 60) return `${Math.floor(so / 60)} giờ ${so % 60} phút`;
  return dinhDangThoiGianPhut(so);
}

// ThanhToan.TrangThaiHoanTien (enum cũ) tương ứng với trạng thái HoanTien.
const TRANG_THAI_THANH_TOAN = {
  waiting_info: 'waiting_info',
  processing: 'processing',
  not_received: 'processing',
  escalated: 'processing',
  declined: 'processing', // G11.J12: giữ 'processing' ở cột cũ (không đổi ENUM ThanhToan.TrangThaiHoanTien)
  refunded: 'refunded',
  received: 'received',
};

const ghiNhatKy = (ketNoi, maNguoi, hanhDong, maHoanTien, chiTiet) =>
  nhatKy.ghiNhatKy(ketNoi, { maNguoiThucHien: maNguoi, hanhDong, doiTuong: 'HoanTien', maDoiTuong: maHoanTien, chiTiet });

async function dongBoThanhToan(ketNoi, hoanTien) {
  await ketNoi.query(
    `UPDATE ThanhToan SET TrangThaiHoanTien=?, SoTienHoan=?, NgayHoan=?,
       TenNganHangHoan=?, MaNganHangHoan=?, SoTaiKhoanHoan=?, ChuTaiKhoanHoan=?
     WHERE MaThanhToan=?`,
    [TRANG_THAI_THANH_TOAN[hoanTien.trangThai], hoanTien.soTien, hoanTien.ngayHoan ?? null,
      hoanTien.tenNganHang ?? null, hoanTien.maNganHang ?? null, hoanTien.soTaiKhoan ?? null,
      hoanTien.chuTaiKhoan ?? null, hoanTien.maThanhToan]);
}

const COT_HOAN_TIEN = `h.MaHoanTien AS maHoanTien, h.MaThanhToan AS maThanhToan, h.MaDatSan AS maDatSan, h.Loai AS loai,
  h.SoTien AS soTien, h.TrangThai AS trangThai, h.TenNganHang AS tenNganHang, h.MaNganHang AS maNganHang,
  h.SoTaiKhoan AS soTaiKhoan, h.ChuTaiKhoan AS chuTaiKhoan, h.HanHoan AS hanHoan, h.AnhChungTu AS anhChungTu,
  h.NgayHoan AS ngayHoan, h.NgayNhacHan AS ngayNhacHan, h.LyDoTuChoi AS lyDoTuChoi, h.NgayTuChoi AS ngayTuChoi`;

// Khoản hoàn "đang mở" (chưa đóng) mới nhất của một thanh toán. `khoa` = FOR UPDATE.
async function layYeuCauDangMo(ketNoi, maThanhToan, khoa = false) {
  const [[dong]] = await ketNoi.query(
    `SELECT ${COT_HOAN_TIEN} FROM HoanTien h
     WHERE h.MaThanhToan=? AND h.TrangThai IN ('waiting_info','processing','not_received','escalated','refunded')
     ORDER BY h.MaHoanTien DESC LIMIT 1 ${khoa ? 'FOR UPDATE' : ''}`,
    [maThanhToan]);
  return dong || null;
}

async function layTheoMa(ketNoi, maHoanTien, khoa = false) {
  const [[dong]] = await ketNoi.query(
    `SELECT ${COT_HOAN_TIEN} FROM HoanTien h WHERE h.MaHoanTien=? ${khoa ? 'FOR UPDATE' : ''}`, [maHoanTien]);
  return dong || null;
}

// Chủ sân sở hữu khoản hoàn (qua đơn → sân → cơ sở) và khách của đơn.
async function layBenLienQuan(ketNoi, maHoanTien) {
  const [[dong]] = await ketNoi.query(
    `SELECT cs.MaChuSan AS maChuSan, d.MaKhachHang AS maKhachHang, d.MaDon AS maDon, cs.TenCoSo AS tenCoSo
     FROM HoanTien h JOIN DatSan d ON d.MaDatSan=h.MaDatSan
       JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
     WHERE h.MaHoanTien=?`, [maHoanTien]);
  return dong || {};
}

// ---------------------------------------------------------------------------------------------------------------------
// Tạo yêu cầu hoàn. `trangThai`: 'processing' (mặc định: chờ chủ sân chuyển) hoặc 'waiting_info' (chờ khách nhập TK nhận hoàn,
// dùng cho khoản Admin xử lý như late_proof). soTien ≤ 0 → không tạo (trả null).
// Tài khoản nhận hoàn khách đã nhập trước đó (nếu có) được chép sang từ ThanhToan.
async function taoYeuCauHoan(ketNoi, {
  maThanhToan, maDatSan, loai = 'cancel', soTien, tyLe = null, lyDo = null, trangThai = 'processing', khoaHan = null,
}) {
  if (!LOAI.includes(loai)) throw new Error(`Loại hoàn tiền không hợp lệ: ${loai}`);
  const soTienHoan = Math.round(Number(soTien) || 0);
  if (soTienHoan <= 0) return null;
  const hanPhut = await layHanHoanPhut(ketNoi, loai, khoaHan);
  const [[tk]] = await ketNoi.query(
    `SELECT TenNganHangHoan AS tenNganHang, MaNganHangHoan AS maNganHang, SoTaiKhoanHoan AS soTaiKhoan,
       ChuTaiKhoanHoan AS chuTaiKhoan FROM ThanhToan WHERE MaThanhToan=?`, [maThanhToan]);
  const [ketQua] = await ketNoi.query(
    `INSERT INTO HoanTien (MaThanhToan, MaDatSan, Loai, LyDo, TyLe, SoTien, TrangThai,
       TenNganHang, MaNganHang, SoTaiKhoan, ChuTaiKhoan, HanHoan)
     VALUES (?,?,?,?,?,?,?,?,?,?,?, NOW() + INTERVAL ? MINUTE)`,
    [maThanhToan, maDatSan, loai, lyDo, tyLe, soTienHoan, trangThai,
      tk?.tenNganHang ?? null, tk?.maNganHang ?? null, tk?.soTaiKhoan ?? null, tk?.chuTaiKhoan ?? null, hanPhut]);
  const hoanTien = await layTheoMa(ketNoi, ketQua.insertId);
  await dongBoThanhToan(ketNoi, { ...hoanTien, tenNganHang: tk?.tenNganHang, maNganHang: tk?.maNganHang,
    soTaiKhoan: tk?.soTaiKhoan, chuTaiKhoan: tk?.chuTaiKhoan });
  return hoanTien;
}

// Đơn quá hạn xác nhận (ThanhToan.TrangThai='late_payment', hoàn 'waiting_info') mà chưa có HoanTien → tạo dòng late_proof.
// Gọi sau các lệnh UPDATE chuyển late_payment (customerService.hetHanDatSan, paymentService.chotHetHan).
async function dongBoHoanTienQuaHan(ketNoi, maThanhToan = null) {
  const loc = maThanhToan ? 'AND t.MaThanhToan=?' : '';
  const [cacDong] = await ketNoi.query(
    `SELECT t.MaThanhToan AS maThanhToan, t.MaDatSan AS maDatSan, t.SoTienHoan AS soTien
     FROM ThanhToan t
     WHERE t.TrangThai='late_payment' AND t.TrangThaiHoanTien='waiting_info' ${loc}
       AND NOT EXISTS (SELECT 1 FROM HoanTien h WHERE h.MaThanhToan=t.MaThanhToan)`,
    maThanhToan ? [maThanhToan] : []);
  for (const dong of cacDong) {
    await taoYeuCauHoan(ketNoi, {
      maThanhToan: dong.maThanhToan, maDatSan: dong.maDatSan, loai: 'late_proof', soTien: dong.soTien,
      tyLe: 100, lyDo: 'Quá hạn giữ chỗ khi chủ sân chưa xác nhận', trangThai: 'waiting_info',
    });
  }
  return cacDong.length;
}

// Khách nhập / sửa tài khoản nhận hoàn (khoản còn đang chờ chuyển). Sai tài khoản → khách sửa, chủ sân chuyển lại.
async function capNhatTaiKhoanNhan(ketNoi, maThanhToan, taiKhoan) {
  await ketNoi.query(
    `UPDATE HoanTien SET TenNganHang=?, MaNganHang=?, SoTaiKhoan=?, ChuTaiKhoan=?
     WHERE MaThanhToan=? AND TrangThai IN ('waiting_info','processing','not_received','escalated')`,
    [taiKhoan.tenNganHang, taiKhoan.maNganHang, taiKhoan.soTaiKhoan, taiKhoan.chuTaiKhoan, maThanhToan]);
}

// Có khiếu nại hoàn tiền đang chờ cho khoản này → báo Admin diễn biến mới (chủ sân đã hoàn / khách đã nhận) để xử lý đúng.
async function baoAdminKhieuNaiHoan(ketNoi, maHoanTien, maLoai, tieuDe, noiDung) {
  const [cacKn] = await ketNoi.query(
    "SELECT MaKhieuNai AS ma FROM KhieuNai WHERE MaHoanTien=? AND Loai='refund' AND TrangThai='pending' AND DaXoa=0", [maHoanTien]);
  const lan = cacKn.length ? await soLanDaHoan(ketNoi, maHoanTien) : 0; // mỗi lần hoàn lại sau "chưa nhận" cần thông báo mới
  for (const { ma } of cacKn) {
    await guiChoQuanTri(ketNoi, {
      loai: 'complaint_received', tieuDe,
      noiDung: `Khiếu nại KN${String(ma).padStart(6, '0')}: ${noiDung}`,
      loaiThamChieu: 'complaint', maThamChieu: ma, khoa: `complaint_refund_update:${ma}:${maLoai}:${lan}`,
    });
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Ảnh chứng từ hoàn: bắt buộc, đúng ảnh JPG/PNG/WEBP (file multer đã lưu ở uploads/). Lỗi → xoá file vừa nhận.
async function kiemTraAnhChungTu(tep) {
  if (!tep) {
    throw AppError.duLieuKhongHopLe('Vui lòng tải ảnh chứng từ chuyển khoản hoàn tiền.', [
      { truong: 'anhChungTu', thongBao: 'Vui lòng tải ảnh chứng từ chuyển khoản hoàn tiền.' }]);
  }
  if (!await laAnhThat(tep.path)) {
    await fs.unlink(tep.path).catch(() => {});
    throw AppError.duLieuKhongHopLe('Chỉ nhận ảnh JPG, PNG, WEBP.', [
      { truong: 'anhChungTu', thongBao: 'Chỉ nhận ảnh JPG, PNG, WEBP.' }]);
  }
  return layDuongDanTep(tep);
}

// Chủ sân hoặc Admin bấm "Đã hoàn": BẮT BUỘC có ảnh chứng từ. `nguoi` = {maNguoiDung, vaiTro:'owner'|'admin'}.
// Cho phép từ processing / not_received / escalated (chưa có người chuyển hoặc khách báo chưa nhận). waiting_info chưa được.
async function danhDauDaHoan(ketNoi, { maHoanTien, nguoi, duongDanAnh }) {
  if (!duongDanAnh) {
    throw AppError.duLieuKhongHopLe('Cần ảnh chứng từ chuyển khoản hoàn tiền.', [
      { truong: 'anhChungTu', thongBao: 'Vui lòng tải ảnh chứng từ chuyển khoản hoàn tiền.' }]);
  }
  const hoanTien = await layTheoMa(ketNoi, maHoanTien, true);
  if (!hoanTien) throw AppError.khongTimThay('Không tìm thấy yêu cầu hoàn tiền');
  if (!TRANG_THAI_CHO_HOAN.includes(hoanTien.trangThai)) {
    throw AppError.biTrung('Yêu cầu hoàn tiền không ở trạng thái chờ hoàn', 'REFUND_NOT_PENDING');
  }
  await ketNoi.query(
    `UPDATE HoanTien SET TrangThai='refunded', AnhChungTu=?, MaNguoiHoan=?, VaiTroHoan=?, NgayHoan=NOW()
     WHERE MaHoanTien=?`,
    [duongDanAnh, nguoi.maNguoiDung, nguoi.vaiTro, maHoanTien]);
  const moi = await layTheoMa(ketNoi, maHoanTien);
  await dongBoThanhToan(ketNoi, moi);
  await ghiNhatKy(ketNoi, nguoi.maNguoiDung, 'danh_dau_da_hoan', maHoanTien,
    `[${nguoi.vaiTro}] hoàn ${dinhDangTien(moi.soTien)} cho đơn ${moi.maDatSan}, có ảnh chứng từ`);
  const ben = await layBenLienQuan(ketNoi, maHoanTien);
  await guiThongBao(ketNoi, {
    maNguoiDung: ben.maKhachHang,
    loai: 'refund_completed',
    tieuDe: 'Bạn đã được hoàn tiền',
    noiDung: `${dinhDangTien(moi.soTien)} của đơn ${ben.maDon} (${ben.tenCoSo}) đã được chuyển hoàn kèm ảnh chứng từ. `
      + 'Nếu chưa nhận được tiền, bạn có thể khiếu nại ở đơn này.',
    loaiThamChieu: 'booking',
    maThamChieu: moi.maDatSan,
    khoa: `refund_completed:${maHoanTien}:${await soLanDaHoan(ketNoi, maHoanTien)}`,
  });
  await baoAdminKhieuNaiHoan(ketNoi, maHoanTien, 'refunded', 'Chủ sân đã hoàn tiền cho khoản đang bị khiếu nại',
    `[${nguoi.vaiTro}] đã chuyển hoàn ${dinhDangTien(moi.soTien)} kèm ảnh chứng từ cho đơn ${ben.maDon}. Admin xem ảnh chứng từ rồi quyết định khiếu nại.`);
  return { maHoanTien: Number(maHoanTien), maThanhToan: moi.maThanhToan, trangThaiHoanTien: 'refunded',
    anhChungTuUrl: moi.anhChungTu };
}

// Mỗi lần chủ sân hoàn lại (sau khi Admin chấp nhận khiếu nại "chưa nhận được tiền hoàn", SoLanChuaNhan +1) cần một thông báo mới → khoá chống trùng theo số lần.
async function soLanDaHoan(ketNoi, maHoanTien) {
  const [[dong]] = await ketNoi.query('SELECT SoLanChuaNhan AS n FROM HoanTien WHERE MaHoanTien=?', [maHoanTien]);
  return dong?.n ?? 0;
}

// ---------------------------------------------------------------------------------------------------------------------
// G11.J12 (UC-14): CHỦ SÂN từ chối hoàn tiền cho đơn bị hệ thống tự hủy do quá hạn duyệt (DatSan NguoiHuy='system', LyDoHuy='Qua han duyet').
// Chỉ chủ sân của đơn; chỉ khoản `processing`/`waiting_info` (đã chuyển/đã đóng thì 409). Ghi `declined` + lý do + giờ, nhật ký
// `tu_choi_hoan_tien`, báo khách (kèm lý do, khách khiếu nại được ngay — G11.J13) và Admin. ThanhToan.TrangThaiHoanTien giữ 'processing'.
const DO_DAI_LY_DO_TU_CHOI = { min: 10, max: 500 };
async function chuSanTuChoiHoan(ketNoi, maChuSan, maHoanTien, lyDo) {
  const hoanTien = await layTheoMa(ketNoi, maHoanTien, true);
  const ben = hoanTien ? await layBenLienQuan(ketNoi, maHoanTien) : {};
  if (!hoanTien || Number(ben.maChuSan) !== Number(maChuSan)) throw AppError.khongTimThay('Không tìm thấy khoản hoàn tiền');
  const lyDoSach = String(lyDo || '').trim();
  if (lyDoSach.length < DO_DAI_LY_DO_TU_CHOI.min || lyDoSach.length > DO_DAI_LY_DO_TU_CHOI.max) {
    throw AppError.duLieuKhongHopLe(`Lý do từ chối phải từ ${DO_DAI_LY_DO_TU_CHOI.min} đến ${DO_DAI_LY_DO_TU_CHOI.max} ký tự.`, [
      { truong: 'lyDo', thongBao: `Lý do phải từ ${DO_DAI_LY_DO_TU_CHOI.min} đến ${DO_DAI_LY_DO_TU_CHOI.max} ký tự.` }]);
  }
  const [[don]] = await ketNoi.query(
    'SELECT NguoiHuy AS nguoiHuy, LyDoHuy AS lyDoHuy, TrangThai AS trangThai FROM DatSan WHERE MaDatSan=?', [hoanTien.maDatSan]);
  if (!don || don.trangThai !== 'cancelled' || don.nguoiHuy !== 'system' || don.lyDoHuy !== LY_DO_HUY_QUA_HAN_DUYET) {
    throw AppError.biTrung('Chỉ từ chối được khoản hoàn của đơn đã tự động hủy do bạn không duyệt kịp hạn.', 'REFUND_DECLINE_NOT_ALLOWED');
  }
  if (!['processing', 'waiting_info'].includes(hoanTien.trangThai)) {
    throw AppError.biTrung('Khoản hoàn này không còn ở trạng thái chờ hoàn nên không thể từ chối.', 'REFUND_NOT_PENDING');
  }
  await ketNoi.query(
    "UPDATE HoanTien SET TrangThai='declined', LyDoTuChoi=?, NgayTuChoi=NOW() WHERE MaHoanTien=?", [lyDoSach, maHoanTien]);
  const moi = await layTheoMa(ketNoi, maHoanTien);
  await dongBoThanhToan(ketNoi, moi);
  await ghiNhatKy(ketNoi, maChuSan, 'tu_choi_hoan_tien', maHoanTien,
    `[owner] từ chối hoàn ${dinhDangTien(moi.soTien)} của đơn ${ben.maDon}: ${lyDoSach}`);
  await guiThongBao(ketNoi, {
    maNguoiDung: ben.maKhachHang, loai: 'refund_declined', tieuDe: 'Chủ sân từ chối hoàn tiền',
    noiDung: `Chủ sân ${ben.tenCoSo} từ chối hoàn ${dinhDangTien(moi.soTien)} của đơn ${ben.maDon}. Lý do: ${lyDoSach} `
      + 'Bạn có thể khiếu nại lên quản trị viên ngay trong chi tiết đơn.',
    loaiThamChieu: 'booking', maThamChieu: moi.maDatSan, khoa: `refund_declined:khach:${maHoanTien}`,
  });
  await guiChoQuanTri(ketNoi, {
    loai: 'refund_requested', tieuDe: 'Chủ sân từ chối hoàn tiền đơn tự hủy',
    noiDung: `Chủ sân ${ben.tenCoSo} từ chối hoàn ${dinhDangTien(moi.soTien)} cho đơn ${ben.maDon} (đơn tự hủy do chủ sân không duyệt kịp). `
      + `Lý do: ${lyDoSach} Khách có thể khiếu nại để Admin xét.`,
    loaiThamChieu: 'payment', maThamChieu: moi.maThanhToan, khoa: `refund_declined:admin:${maHoanTien}`,
  });
  return { maHoanTien: Number(maHoanTien), trangThaiHoanTien: 'declined', lyDoTuChoi: lyDoSach };
}

// G11.K4: khoản hoàn sinh từ khiếu nại (đơn chủ sân từ chối thanh toán) mà gậy bị thu hồi (kháng nghị thành công / Admin thu hồi
// khiếu nại): khoản CHƯA chuyển (chưa có ảnh chứng từ) → declined; đã chuyển/đã nhận thì giữ nguyên. Trả true nếu đã chuyển declined.
async function chotKhongHoanKhiThuHoiPhat(ketNoi, maHoanTien, lyDo) {
  if (!maHoanTien) return false;
  const hoanTien = await layTheoMa(ketNoi, maHoanTien, true);
  if (!hoanTien || !['processing', 'waiting_info', 'not_received', 'escalated'].includes(hoanTien.trangThai) || hoanTien.anhChungTu) return false;
  await ketNoi.query(
    "UPDATE HoanTien SET TrangThai='declined', LyDoTuChoi=?, NgayTuChoi=NOW() WHERE MaHoanTien=?",
    [String(lyDo).slice(0, 500), maHoanTien]);
  const moi = await layTheoMa(ketNoi, maHoanTien);
  await dongBoThanhToan(ketNoi, moi);
  await ghiNhatKy(ketNoi, null, 'chot_khong_hoan_do_thu_hoi_gay', maHoanTien, String(lyDo).slice(0, 255));
  const ben = await layBenLienQuan(ketNoi, maHoanTien);
  await guiThongBao(ketNoi, {
    maNguoiDung: ben.maKhachHang, loai: 'refund_declined', tieuDe: 'Khoản hoàn tiền đã bị hủy',
    noiDung: `Khoản hoàn ${dinhDangTien(moi.soTien)} của đơn ${ben.maDon} không còn hiệu lực vì quyết định khiếu nại đã được xem xét lại. `
      + `Lý do: ${String(lyDo).slice(0, 200)}`,
    loaiThamChieu: 'booking', maThamChieu: moi.maDatSan, khoa: `refund_declined:thu_hoi:${maHoanTien}`,
  });
  return true;
}

// ---------------------------------------------------------------------------------------------------------------------
// Quá HanHoan (+ refund_overdue_grace_minutes) → escalated + báo Admin, khách, chủ sân (thang bậc khóa nhận đặt mới nối sang G5).
async function leoThang(ketNoi, maHoanTien) {
  const hoanTien = await layTheoMa(ketNoi, maHoanTien, true);
  if (!hoanTien || !['processing', 'not_received'].includes(hoanTien.trangThai)) return false;
  await ketNoi.query("UPDATE HoanTien SET TrangThai='escalated', NgayLeoThang=NOW() WHERE MaHoanTien=?", [maHoanTien]);
  await ghiNhatKy(ketNoi, null, 'leo_thang_hoan_tien', maHoanTien, `Quá hạn hoàn ${dinhDangTien(hoanTien.soTien)}, chuyển Admin`);
  const ben = await layBenLienQuan(ketNoi, maHoanTien);
  // G9.C10: khoản này đã có khiếu nại hoàn tiền được Admin chấp nhận (hạn mới = refund_grace_hours) mà chủ sân vẫn không hoàn.
  // Khách không khiếu nại lần 2 được (UNIQUE (MaDatSan, Loai)) → báo Admin xử lý trực tiếp thay vì chờ khách.
  const [[khieuNaiDaChapNhan]] = await ketNoi.query(
    "SELECT MaKhieuNai AS maKhieuNai FROM KhieuNai WHERE MaHoanTien=? AND Loai='refund' AND TrangThai='upheld' AND DaXoa=0 LIMIT 1", [maHoanTien]);
  if (khieuNaiDaChapNhan) {
    await guiChoQuanTri(ketNoi, {
      loai: 'refund_escalated', tieuDe: 'Chủ sân vẫn không hoàn tiền sau khi khiếu nại được chấp nhận',
      noiDung: `Đơn ${ben.maDon} (${ben.tenCoSo}): khiếu nại hoàn tiền đã được chấp nhận nhưng chủ sân vẫn chưa hoàn `
        + `${dinhDangTien(hoanTien.soTien)} trong hạn mới. Khách không khiếu nại lần 2 được, Admin cần xử lý trực tiếp `
        + `(có thể khoá nhận đặt mới của chủ sân #${ben.maChuSan} qua PATCH /quan-tri/chu-san/${ben.maChuSan}/khoa-dat-moi).`,
      loaiThamChieu: 'complaint', maThamChieu: Number(khieuNaiDaChapNhan.maKhieuNai),
      khoa: `refund_escalated_truc_tiep:${maHoanTien}`,
    });
  } else {
    await guiChoQuanTri(ketNoi, {
      loai: 'refund_escalated', tieuDe: 'Hoàn tiền quá hạn cần xử lý',
      noiDung: `Chủ sân chưa hoàn ${dinhDangTien(hoanTien.soTien)} cho đơn ${ben.maDon} (${ben.tenCoSo}) dù đã quá hạn.`,
      loaiThamChieu: 'payment', maThamChieu: hoanTien.maThanhToan, khoa: `refund_escalated:${maHoanTien}`,
    });
  }
  await guiThongBao(ketNoi, {
    maNguoiDung: ben.maKhachHang, loai: 'refund_escalated', tieuDe: 'Hoàn tiền đang được Admin theo dõi',
    noiDung: `Khoản hoàn ${dinhDangTien(hoanTien.soTien)} của đơn ${ben.maDon} đã quá hạn, Admin đã được báo để hỗ trợ bạn.`,
    loaiThamChieu: 'booking', maThamChieu: hoanTien.maDatSan, khoa: `refund_escalated_khach:${maHoanTien}`,
  });
  await guiThongBao(ketNoi, {
    // G17.F4: thông báo "quá hạn hoàn tiền" cho chủ sân — đúng 1 lần/khoản nhờ khoá `refund_escalated_chu_san:<ma>`.
    maNguoiDung: ben.maChuSan, loai: 'refund_escalated', tieuDe: 'Quá hạn hoàn tiền cho khách',
    noiDung: `Quá hạn hoàn tiền: đơn ${ben.maDon} (${ben.tenCoSo}) cần hoàn ${dinhDangTien(hoanTien.soTien)} cho khách đã quá hạn và được chuyển cho Admin xử lý. `
      + 'Bạn vẫn có thể chuyển khoản và tải ảnh chứng từ trong mục Hoàn tiền ngay để hoàn tất.',
    loaiThamChieu: 'payment', maThamChieu: hoanTien.maThanhToan, khoa: `refund_escalated_chu_san:${maHoanTien}`,
  });
  return true;
}

// G9.C5: nhắc chủ sân hoàn tiền theo MỐC (loại thông báo `refund_expiring`).
//   - Hạn ngắn (tổng hạn ≤ refund_deadline_minutes_owner_cancel, vd 30'): refund_reminder_steps_short (20/10/5).
//   - Hạn dài (G17: 48 giờ khách tự hủy, 24 giờ hệ thống tự hủy, hoặc hạn đặt lại sau khi Admin chấp nhận khiếu nại): refund_reminder_steps_long (mặc định 2880/1440/720/360/60/30/10).
//   Mốc lớn hơn HOẶC BẰNG tổng hạn bị bỏ. Mỗi lượt chọn mốc nhỏ nhất s thoả conPhut <= s (KHÔNG dồn: khoản còn 20' chỉ nhận mốc 30',
//   không gửi bù 48h/24h/12h/6h/60'); chống trùng KhoaChongTrung 'refund_expiring:<maHoanTien>:<s>' (job chạy lại/restart server không gửi lại;
//   Admin đặt lại hạn thì complaintService gọi giaiPhongKhoaNhac để nhắc lại từ đầu). Chỉ khoản `processing`/`not_received`.
//   G17.F3: nội dung nêu số tiền, mã đơn, thời gian còn lại; mốc ≤ 60' = mức khẩn (tiêu đề "Sắp hết hạn hoàn tiền cho khách").
//   Trả số thông báo THỰC SỰ đã gửi (khoản đã nhắc mốc này rồi không tính).
async function nhacTheoMoc(ketNoi) {
  const hanNganToiDa = await layCauHinhSo(ketNoi, 'refund_deadline_minutes_owner_cancel', HAN_CHU_SAN_HUY_MAC_DINH_PHUT);
  const mocNgan = await layCauHinhDanhSach(ketNoi, 'refund_reminder_steps_short', [20, 10, 5]);
  const mocDai = await layCauHinhDanhSach(ketNoi, 'refund_reminder_steps_long', [2880, 1440, 720, 360, 60, 30, 10]);
  const mocLonNhat = Math.max(mocNgan[0], mocDai[0]);
  const [cacKhoan] = await ketNoi.query(
    `SELECT MaHoanTien AS ma,
       GREATEST(CEIL(TIMESTAMPDIFF(SECOND, NOW(), HanHoan) / 60), 1) AS conPhut,
       TIMESTAMPDIFF(MINUTE, NgayTao, HanHoan) AS tongHanPhut
     FROM HoanTien
     WHERE TrangThai IN ('processing','not_received') AND HanHoan IS NOT NULL
       AND HanHoan > NOW() AND HanHoan <= NOW() + INTERVAL ? MINUTE
     ORDER BY HanHoan, MaHoanTien LIMIT 200`, [mocLonNhat]); // hạn gần nhất trước để khoản sắp hết hạn không bị đẩy ra ngoài giới hạn 200
  let soNhac = 0;
  for (const khoan of cacKhoan) {
    const tongHan = Number(khoan.tongHanPhut);
    const moc = chonMocNhac(Number(khoan.conPhut), tongHan <= hanNganToiDa ? mocNgan : mocDai, tongHan);
    if (moc === null) continue;
    const hoanTien = await layTheoMa(ketNoi, khoan.ma, true);
    if (!hoanTien || !['processing', 'not_received'].includes(hoanTien.trangThai)) continue;
    const ben = await layBenLienQuan(ketNoi, khoan.ma);
    const khan = moc <= MOC_KHAN_PHUT;
    const conLai = dinhDangConLai(khoan.conPhut);
    const daGui = await guiThongBao(ketNoi, {
      maNguoiDung: ben.maChuSan, loai: 'refund_expiring',
      tieuDe: khan ? 'Sắp hết hạn hoàn tiền cho khách' : 'Nhắc hoàn tiền cho khách',
      noiDung: `${khan ? 'Sắp hết hạn: đơn' : 'Đơn'} ${ben.maDon} (${ben.tenCoSo}) cần hoàn ${dinhDangTien(hoanTien.soTien)} cho khách, còn ${conLai}. `
        + 'Vui lòng chuyển khoản và tải ảnh chứng từ trong mục Hoàn tiền, quá hạn khoản này sẽ chuyển cho Admin xử lý.',
      loaiThamChieu: 'payment', maThamChieu: hoanTien.maThanhToan, khoa: `refund_expiring:${khoan.ma}:${moc}`,
    });
    if (daGui) soNhac += 1;
  }
  return soNhac;
}

// Một lượt job (G9.C5, chu kỳ 1 phút):
//   1) khoản `processing`/`not_received` qua HanHoan + refund_overdue_grace_minutes (mặc định 0) → `escalated` NGAY,
//      báo Admin + khách + chủ sân (không còn nhánh "nhắc quá hạn rồi chờ refund_grace_hours"). Chủ sân vẫn hoàn được khi escalated.
//   2) khoản còn hạn → nhắc theo mốc (nhacTheoMoc).
async function chayJobHanHoan(ketNoi) {
  const gracePhut = await layCauHinhSo(ketNoi, 'refund_overdue_grace_minutes', 0);
  const [cacLeoThang] = await ketNoi.query(
    `SELECT MaHoanTien AS ma FROM HoanTien
     WHERE TrangThai IN ('processing','not_received') AND HanHoan IS NOT NULL AND HanHoan + INTERVAL ? MINUTE < NOW()
     ORDER BY MaHoanTien LIMIT 200 FOR UPDATE`, [gracePhut]);
  let soLeoThang = 0;
  for (const { ma } of cacLeoThang) if (await leoThang(ketNoi, ma)) soLeoThang += 1;
  const soNhac = await nhacTheoMoc(ketNoi);
  return { soNhac, soLeoThang };
}

module.exports = {
  LOAI, TRANG_THAI_CHO_HOAN,
  taoYeuCauHoan, dongBoHoanTienQuaHan, capNhatTaiKhoanNhan, kiemTraAnhChungTu,
  danhDauDaHoan, chuSanTuChoiHoan, chotKhongHoanKhiThuHoiPhat, leoThang, nhacTheoMoc, chayJobHanHoan,
  layYeuCauDangMo, layTheoMa, dongBoThanhToan, layHanHoanPhut, dinhDangThoiGianPhut, dinhDangConLai,
};
