const { pool, thucHienGiaoDich } = require('../config/db');
const AppError = require('../utils/AppError');
const { guiThongBao, guiChoQuanTri, rutGonVanBan, giaiPhongKhoaNhac } = require('./notificationService');

const nhatKy = require('./nhatKyService');
const { layCauHinhSo } = require('./cauHinhService');
const { dinhDangTien } = require('./notificationService');
const sanCoSo = require('./sanCoSoService');
const { ngatKetNoiNguoiDung } = require('../realtime/phat');
const hoanTienService = require('./hoanTienService');
const chungTuService = require('./chungTuService');
const { LY_DO_HUY_QUA_HAN_DUYET, DA_THANH_TOAN } = require('../utils/trangThaiDon');

const GIO_HAN_HOAN_LAI_MAC_DINH = 24;
// Hạn chủ sân phản hồi/giải trình khiếu nại (giờ). Quá hạn mà chưa phản hồi → Admin thấy cờ "quá hạn phản hồi" và có thể xử lý ngay.
const GIO_PHAN_HOI_MAC_DINH = 24;
// Hạn chủ sân kháng nghị quyết định chấp nhận khiếu nại (giờ, kể từ lúc Admin xử lý).
const GIO_KHANG_NGHI_MAC_DINH = 24; // G9.C1: appeal_hours 48 → 24
// Mã hiển thị của khiếu nại, vd KN000123 (chủ sân / Admin / khách dùng chung để tra cứu).
const maKhieuNaiHienThi = (ma) => `KN${String(ma).padStart(6, '0')}`;

// Khiếu nại chủ sân.
//  - Khách luôn có nút "Khiếu nại chủ sân" ở mọi đơn đặt qua app: đang chờ chủ sân duyệt ảnh chuyển khoản,
//    bị từ chối, đã thanh toán, ngay khi huỷ, và đơn đã huỷ. Mỗi đơn chỉ khiếu nại một lần.
//  - Admin đọc, rồi quyết định:  upheld (đúng)  → cộng 1 lần vi phạm cho chủ sân;  rejected → không tính.
//  - Số khiếu nại `upheld` của chủ sân: 1 = cảnh cáo · 2 = cảnh cáo nghiêm trọng (sắp bị khoá) · 3 = khoá tài khoản.
const SO_LAN_KHOA = 3;
const MUC_XU_LY = { 1: 'warning', 2: 'severe_warning' };
// Lý do ghi vào NguoiDung.LyDoKhoa khi đủ SO_LAN_KHOA gậy. G9.D3 dựa vào đúng chuỗi này để nhận ra tài khoản
// "chỉ bị khoá do gậy" (khoá tay bởi Admin có lý do khác nên không bao giờ bị tự mở khoá).
const lyDoKhoaTuDong = () => `Bị khoá do ${SO_LAN_KHOA} lần khiếu nại được xác nhận`;

function xacDinhMucXuLy(soLanViPham) {
  if (soLanViPham >= SO_LAN_KHOA) return 'banned';
  return MUC_XU_LY[soLanViPham] || 'none';
}

// Bằng chứng Admin đính kèm khi quyết định: mảng đường dẫn ảnh lưu dạng JSON (tối đa 3).
const docBangChung = (chuoi) => {
  try { const mang = JSON.parse(chuoi || '[]'); return Array.isArray(mang) ? mang : []; } catch { return []; }
};

// Số gậy đang tính của chủ sân: bỏ gậy đã thu hồi (revoked) và gậy đã hết hiệu lực.
async function demGayHieuLuc(ketNoi, maChuSan) {
  const [[dem]] = await ketNoi.query(
    `SELECT COUNT(*) AS so FROM Gay WHERE MaChuSan=? AND TrangThai IN ('active','appealed')
       AND (HetHieuLuc IS NULL OR HetHieuLuc > NOW())`, [maChuSan]);
  return Number(dem.so);
}

// Có 2 loại khiếu nại (mỗi đơn tối đa 1 khiếu nại mỗi loại):
//  - 'service' (G11.J6 + G11.K1), chỉ nhận 2 loại đơn:
//      (a) đơn "Đã tự động hủy" vì chủ sân KHÔNG DUYỆT KỊP hạn (DatSan cancelled + NguoiHuy='system' + LyDoHuy='Qua han duyet') → "[Chậm duyệt]";
//      (b) đơn bị CHỦ SÂN từ chối thanh toán (DatSan cancelled + NguoiHuy='owner' + ThanhToan 'failed') → "[Từ chối thanh toán]"
//          (Admin chấp nhận = đánh gậy chủ sân + buộc hoàn 100%, xem xuLyKhieuNai). NguoiHuy='admin' → 400 (Q23).
//    Đơn còn chờ duyệt (confirming) KHÔNG khiếu nại được: quá hạn thì job tự hủy trong ≤ 1 phút (G11.J4).
//  - 'refund': khoản hoàn đã quá `HoanTien.HanHoan` mà chủ sân chưa hoàn, hoặc chủ sân TỪ CHỐI hoàn (declined, G11.J13) → khiếu nại ngay.
// G14 + G17.E: PHÂN LOẠI khiếu nại = lý do khách chọn trong form khiếu nại duy nhất của app (6 lý do, thứ tự hiển thị như dưới):
//   cham_duyet / tu_choi_thanh_toan / khac            → Loai='service' (mỗi đơn 1 khiếu nại loại này)
//   tu_choi_hoan_tien / da_hoan_chua_nhan / chua_hoan_tien → Loai='refund'  (mỗi đơn 1 khiếu nại loại này)
// Nhãn hiển thị (đã đổi ở G17.E cho dễ hiểu; MÃ lưu DB giữ nguyên để không phải migration):
//   cham_duyet         = "Chủ sân chậm duyệt"            — đơn bị hệ thống tự hủy do chủ sân không duyệt kịp
//   tu_choi_hoan_tien  = "Chủ sân từ chối hoàn tiền"     — chủ sân bấm từ chối hoàn (declined)
//   da_hoan_chua_nhan  = "Chưa nhận được tiền hoàn"      — MỚI: chủ sân báo đã hoàn (refunded, có ảnh chứng từ) nhưng khách chưa nhận
//   tu_choi_thanh_toan = "Đã thanh toán nhưng bị từ chối" — chủ sân từ chối ảnh chuyển khoản (đơn hủy, ThanhToan failed)
//   chua_hoan_tien     = "Chủ sân chậm hoàn tiền"        — khoản hoàn đã quá HanHoan mà chủ sân chưa hoàn
//   khac               = "Lý do khác"
// 'khac' nhận mọi đơn đặt qua app ĐÃ THANH TOÁN hoặc bị tự hủy quá hạn duyệt (xem coTheKhieuNai ở customerService); không kích hoạt luồng buộc hoàn 100%.
const PHAN_LOAI = {
  cham_duyet: { nhan: 'Chủ sân chậm duyệt', tienTo: '[Chậm duyệt]' },
  tu_choi_hoan_tien: { nhan: 'Chủ sân từ chối hoàn tiền', tienTo: '[Hoàn tiền]' },
  da_hoan_chua_nhan: { nhan: 'Chưa nhận được tiền hoàn', tienTo: '[Hoàn tiền]' },
  tu_choi_thanh_toan: { nhan: 'Đã thanh toán nhưng bị từ chối', tienTo: '[Từ chối thanh toán]' },
  chua_hoan_tien: { nhan: 'Chủ sân chậm hoàn tiền', tienTo: '[Hoàn tiền]' },
  khac: { nhan: 'Lý do khác', tienTo: '[Khác]' },
};
const DANH_SACH_PHAN_LOAI = Object.keys(PHAN_LOAI);
const PHAN_LOAI_HOAN_TIEN = ['chua_hoan_tien', 'tu_choi_hoan_tien', 'da_hoan_chua_nhan'];
// Nội dung lưu = nhãn lý do + (mô tả của khách nếu có). Mô tả tùy chọn, riêng 'khac' bắt buộc (validators/customer.js).
const ghepNoiDungKhieuNai = (phanLoai, moTa) => {
  const nhan = PHAN_LOAI[phanLoai].nhan;
  const chu = String(moTa || '').trim();
  return chu ? `${nhan}: ${chu}` : nhan;
};
// Phân loại + loại vụ việc suy từ dữ liệu (dòng cũ chưa có PhanLoai): dùng chung cho danh sách khách / chủ sân / Admin.
const SQL_PHAN_LOAI = `COALESCE(k.PhanLoai, CASE WHEN k.Loai='refund' THEN 'chua_hoan_tien' WHEN d.NguoiHuy='owner' THEN 'tu_choi_thanh_toan' ELSE 'cham_duyet' END)`;
const SQL_LOAI_VU_VIEC = `CASE WHEN k.PhanLoai='khac' THEN 'khac' WHEN k.Loai='refund' THEN 'hoan_tien' WHEN d.NguoiHuy='owner' THEN 'tu_choi_thanh_toan' ELSE 'cham_duyet' END`;

// Cổng DUY NHẤT khách gửi khiếu nại (POST /khach/dat-san/:maDatSan/khieu-nai).
// Có `phanLoai` (app mới): hai loại hoàn tiền chuyển sang luồng khoản hoàn của đơn; các loại còn lại là khiếu nại chủ sân.
// Không có `phanLoai` (app cũ): giữ cách cũ, tự suy từ trạng thái đơn.
async function guiKhieuNai(maKhachHang, maDatSan, { noiDung, moTa, phanLoai }) {
  if (phanLoai !== undefined && !PHAN_LOAI[phanLoai]) throw AppError.duLieuKhongHopLe('Vui lòng chọn lý do khiếu nại.');
  const noiDungGoc = phanLoai ? ghepNoiDungKhieuNai(phanLoai, moTa) : noiDung;
  if (PHAN_LOAI_HOAN_TIEN.includes(phanLoai)) {
    const [[ht]] = await pool.query(
      `SELECT h.MaHoanTien AS maHoanTien FROM HoanTien h JOIN DatSan d ON d.MaDatSan=h.MaDatSan
       WHERE h.MaDatSan=? AND d.MaKhachHang=? ORDER BY h.MaHoanTien DESC LIMIT 1`, [maDatSan, maKhachHang]);
    if (!ht) {
      throw AppError.duLieuKhongHopLe(
        'Đơn này chưa có khoản hoàn tiền nên chưa khiếu nại việc hoàn tiền được. Bạn hãy chọn lý do khác phù hợp hơn.');
    }
    return guiKhieuNaiHoanTien(maKhachHang, ht.maHoanTien, { lyDo: noiDungGoc, phanLoai });
  }
  return guiKhieuNaiChuSan(maKhachHang, maDatSan, { noiDungGoc, phanLoai });
}

async function guiKhieuNaiChuSan(maKhachHang, maDatSan, { noiDungGoc, phanLoai }) {
  return thucHienGiaoDich(async (ketNoi) => {
    const [[don]] = await ketNoi.query(
      `SELECT d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.TrangThai AS trangThai, d.TenKhach AS tenKhach,
         d.NguoiHuy AS nguoiHuy, d.LyDoHuy AS lyDoHuy,
         DATE_FORMAT(d.NgayChoi, '%d/%m/%Y') AS ngayChoi, TIME_FORMAT(d.GioBatDau, '%H:%i') AS gioBatDau,
         TIME_FORMAT(d.GioKetThuc, '%H:%i') AS gioKetThuc,
         s.TenSan AS tenSan, cs.MaCoSo AS maCoSo, cs.TenCoSo AS tenCoSo, cs.MaChuSan AS maChuSan,
         DATE_FORMAT(NOW(), '%H:%i %d/%m/%Y') AS luc
       FROM DatSan d JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
       WHERE d.MaDatSan=? AND d.MaKhachHang=? AND d.Nguon='app' FOR UPDATE`,
      [maDatSan, maKhachHang]);
    if (!don) throw AppError.khongTimThay('Không tìm thấy đơn đặt sân');

    // Trạng thái thanh toán của đợt (đơn lịch cố định dùng chung 1 thanh toán của buổi đầu).
    const [[thanhToan]] = await ketNoi.query(
      `SELECT t.TrangThai AS trangThai, t.SoTien AS soTien, t.LyDoLoi AS lyDoLoi
       FROM DatSan d JOIN ThanhToan t ON t.MaDatSan=CASE
         WHEN d.MaLichCoDinh IS NULL THEN COALESCE(d.MaNhomDat, d.MaDatSan)
         ELSE (SELECT MIN(d2.MaDatSan) FROM DatSan d2 WHERE d2.MaLichCoDinh=d.MaLichCoDinh)
       END
       WHERE d.MaDatSan=?`, [maDatSan]);
    const daTuHuyQuaHan = don.trangThai === 'cancelled' && don.nguoiHuy === 'system' && don.lyDoHuy === LY_DO_HUY_QUA_HAN_DUYET;
    const biAdminTuChoi = don.trangThai === 'cancelled' && don.nguoiHuy === 'admin' && thanhToan?.trangThai === 'failed';
    const biChuSanTuChoi = don.trangThai === 'cancelled' && don.nguoiHuy === 'owner' && thanhToan?.trangThai === 'failed';
    if (biAdminTuChoi) {
      throw AppError.duLieuKhongHopLe('Đơn này do quản trị viên từ chối thanh toán nên không khiếu nại chủ sân được.');
    }
    // G17.E: khách CHỈ khiếu nại được khi đã thanh toán (đã gửi ảnh chuyển khoản/được duyệt/bị từ chối...) hoặc đơn bị hệ thống tự hủy
    // do quá hạn duyệt. Đơn mới giữ chỗ chưa thanh toán (ThanhToan 'pending'/'expired') KHÔNG khiếu nại được — app không hiện nút.
    if (!daTuHuyQuaHan && !DA_THANH_TOAN.includes(thanhToan?.trangThai)) {
      throw AppError.duLieuKhongHopLe('Đơn này chưa thanh toán nên chưa khiếu nại được. Bạn chỉ khiếu nại được sau khi đã thanh toán, hoặc khi đơn bị tự động hủy do chủ sân duyệt quá hạn.');
    }
    // G14: kiểm lý do khách chọn có khớp trạng thái đơn không; 'khac' không bị ràng buộc thêm.
    if (phanLoai === 'cham_duyet' && !daTuHuyQuaHan) {
      throw AppError.duLieuKhongHopLe('Đơn này không bị tự động hủy vì chủ sân chậm duyệt. Bạn hãy chọn đúng lý do, hoặc chọn "Lý do khác".');
    }
    if (phanLoai === 'tu_choi_thanh_toan' && !biChuSanTuChoi) {
      throw AppError.duLieuKhongHopLe('Chủ sân chưa từ chối thanh toán của đơn này. Bạn hãy chọn đúng lý do, hoặc chọn "Lý do khác".');
    }
    if (!phanLoai && !daTuHuyQuaHan && !biChuSanTuChoi) {
      throw AppError.duLieuKhongHopLe(
        'Chỉ khiếu nại được khi đơn đã tự động hủy vì chủ sân không duyệt kịp hạn, hoặc khi chủ sân từ chối thanh toán của bạn. '
        + 'Nếu bạn huỷ đơn mà chưa nhận được tiền hoàn, hãy dùng nút "Chưa nhận được tiền hoàn".');
    }
    const [[daCo]] = await ketNoi.query(
      "SELECT MaKhieuNai AS maKhieuNai FROM KhieuNai WHERE MaDatSan=? AND Loai='service'", [maDatSan]);
    if (daCo) throw AppError.biTrung('Bạn đã khiếu nại đơn này rồi.');

    // Phân loại cuối cùng (app cũ không gửi → suy từ trạng thái đơn như trước).
    const loaiLuu = phanLoai || (biChuSanTuChoi ? 'tu_choi_thanh_toan' : 'cham_duyet');
    const laTuChoi = loaiLuu === 'tu_choi_thanh_toan';
    const laKhac = loaiLuu === 'khac';
    const noiDung = noiDungGoc;
    const tienTo = PHAN_LOAI[loaiLuu].tienTo;
    const noiDungLuu = noiDung.startsWith(tienTo) ? noiDung : `${tienTo} ${noiDung}`;
    // Chậm duyệt / từ chối thanh toán luôn là khiếu nại sau khi đơn đã hủy (G11.K1); 'khac' theo trạng thái đơn.
    const giaiDoanLuu = (laKhac && don.trangThai !== 'cancelled') ? 'after_payment' : 'after_cancel';
    const gioPhanHoi = await layCauHinhSo(ketNoi, 'complaint_owner_reply_hours', GIO_PHAN_HOI_MAC_DINH);
    const [ketQua] = await ketNoi.query(
      `INSERT INTO KhieuNai (MaDatSan, MaKhachHang, MaChuSan, MaCoSo, Loai, PhanLoai, GiaiDoan, NoiDung, HanPhanHoi)
       VALUES (?,?,?,?,'service',?,?,?, NOW() + INTERVAL ? HOUR)`,
      [maDatSan, maKhachHang, don.maChuSan, don.maCoSo, loaiLuu, giaiDoanLuu, noiDungLuu, gioPhanHoi]);
    const maKhieuNai = ketQua.insertId;
    const soTien = dinhDangTien(thanhToan?.soTien ?? 0);
    const chiTietDon = `Cơ sở: ${don.tenCoSo}. Đơn ${don.maDon} (${don.tenSan}, ${don.ngayChoi} ${don.gioBatDau}-${don.gioKetThuc}). `
      + `Lý do: ${rutGonVanBan(noiDung, 170)}`;

    await guiThongBao(ketNoi, {
      maNguoiDung: maKhachHang,
      loai: 'complaint_received',
      tieuDe: 'Đã gửi khiếu nại',
      noiDung: `Khiếu nại của bạn về đơn ${don.maDon} (${don.tenCoSo}) đã được gửi tới quản trị viên. `
        + 'Bạn sẽ nhận thông báo khi có kết quả.',
      loaiThamChieu: 'complaint',
      maThamChieu: maKhieuNai,
      khoa: `complaint_sent:${maKhieuNai}`,
    });
    await guiThongBao(ketNoi, {
      maNguoiDung: don.maChuSan,
      loai: 'complaint_received',
      tieuDe: laTuChoi ? 'Khách khiếu nại việc bạn từ chối thanh toán'
        : (laKhac ? 'Khách gửi khiếu nại về đơn đặt sân' : 'Khiếu nại: bạn không duyệt đơn kịp hạn'),
      noiDung: laTuChoi
        ? `${don.tenKhach} khiếu nại bạn từ chối thanh toán đơn ${don.maDon} lúc ${don.luc}. `
          + `Nếu Admin xác nhận bạn sẽ bị 1 gậy và phải hoàn 100% = ${soTien}. ${chiTietDon}`
        : (laKhac
          ? `${don.tenKhach} gửi khiếu nại (lý do khác) lúc ${don.luc}. ${chiTietDon}`
          : `${don.tenKhach} khiếu nại (chậm duyệt) lúc ${don.luc}. ${chiTietDon}`),
      loaiThamChieu: 'complaint',
      maThamChieu: maKhieuNai,
      khoa: `complaint_owner:${maKhieuNai}`,
    });
    await guiChoQuanTri(ketNoi, {
      loai: 'complaint_received',
      tieuDe: laTuChoi ? 'Khiếu nại mới (bị từ chối thanh toán) cần xử lý'
        : (laKhac ? 'Khiếu nại mới (khác) cần xử lý' : 'Khiếu nại mới (chậm duyệt) cần xử lý'),
      noiDung: `${don.tenKhach} khiếu nại chủ sân lúc ${don.luc}. ${chiTietDon}`
        + (laTuChoi ? ` Số tiền khách đã chuyển: ${soTien}. Lý do chủ sân từ chối: ${rutGonVanBan(thanhToan.lyDoLoi || '(không ghi)', 150)}` : ''),
      loaiThamChieu: 'complaint',
      maThamChieu: maKhieuNai,
      khoa: `complaint_admin:${maKhieuNai}`,
    });
    return { maKhieuNai, maKhieuNaiHienThi: maKhieuNaiHienThi(maKhieuNai), phanLoai: loaiLuu, trangThai: 'pending', maDatSan: Number(maDatSan) };
  });
}

async function guiKhieuNaiHoanTien(maKhachHang, maHoanTien, { lyDo, phanLoai }) {
  return thucHienGiaoDich(async (ketNoi) => {
    const [[ht]] = await ketNoi.query(
      `SELECT h.MaHoanTien AS maHoanTien, h.MaDatSan AS maDatSan, h.TrangThai AS trangThai, h.SoTien AS soTien,
         -- G17: HanHoan là hạn thực tế của từng khoản (khách tự hủy 48 giờ, hệ thống tự hủy 24 giờ, chủ sân hủy 30 phút, hạn đặt lại sau khiếu nại refund_grace_hours); không suy từ loại.
         (h.HanHoan IS NOT NULL AND h.HanHoan < NOW()) AS daDuCho,
         DATE_FORMAT(h.HanHoan, '%H:%i %d/%m/%Y') AS moKhiNao,
         d.MaDon AS maDon, d.TenKhach AS tenKhach, d.MaKhachHang AS maKhach, d.NguoiHuy AS nguoiHuy, d.LyDoHuy AS lyDoHuy,
         h.LyDoTuChoi AS lyDoTuChoi,
         s.TenSan AS tenSan, cs.MaCoSo AS maCoSo, cs.TenCoSo AS tenCoSo, cs.MaChuSan AS maChuSan,
         DATE_FORMAT(NOW(), '%H:%i %d/%m/%Y') AS luc
       FROM HoanTien h JOIN DatSan d ON d.MaDatSan=h.MaDatSan
         JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
       WHERE h.MaHoanTien=? FOR UPDATE`,
      [maHoanTien]);
    if (!ht || Number(ht.maKhach) !== Number(maKhachHang)) throw AppError.khongTimThay('Không tìm thấy yêu cầu hoàn tiền');
    // G11.J13: chủ sân TỪ CHỐI hoàn cho đơn tự hủy quá hạn duyệt → khách khiếu nại NGAY (không chờ HanHoan).
    const chuSanTuChoiHoan = ht.trangThai === 'declined' && ht.nguoiHuy === 'system' && ht.lyDoHuy === LY_DO_HUY_QUA_HAN_DUYET;
    // G17.E: chủ sân đã báo ĐÃ HOÀN (refunded, có ảnh chứng từ) mà khách chưa nhận → khiếu nại NGAY (không chờ HanHoan), chỉ lý do da_hoan_chua_nhan.
    // `received` (khách đã xác nhận ở bản cũ) coi như đã đóng, không mở lại.
    const daBaoDaHoan = ht.trangThai === 'refunded';
    // G14: lý do khách chọn phải khớp tình trạng khoản hoàn.
    if (phanLoai === 'da_hoan_chua_nhan' && !daBaoDaHoan) {
      throw AppError.duLieuKhongHopLe('Chủ sân chưa báo đã hoàn tiền của đơn này. Bạn hãy chọn lý do \"Chủ sân chậm hoàn tiền\", hoặc \"Lý do khác\".');
    }
    if (daBaoDaHoan && phanLoai && phanLoai !== 'da_hoan_chua_nhan') {
      throw AppError.duLieuKhongHopLe('Chủ sân đã báo chuyển hoàn tiền của đơn này. Nếu chưa nhận được tiền, hãy chọn lý do \"Chưa nhận được tiền hoàn\".');
    }
    if (phanLoai === 'tu_choi_hoan_tien' && !chuSanTuChoiHoan) {
      throw AppError.duLieuKhongHopLe('Chủ sân chưa từ chối hoàn tiền của đơn này. Bạn hãy chọn đúng lý do, hoặc chọn \"Lý do khác\".');
    }
    if (phanLoai === 'chua_hoan_tien' && chuSanTuChoiHoan) {
      throw AppError.duLieuKhongHopLe('Chủ sân đã từ chối hoàn tiền của đơn này. Bạn hãy chọn lý do \"Chủ sân từ chối hoàn tiền\".');
    }
    if (ht.trangThai === 'declined' && !chuSanTuChoiHoan) {
      throw AppError.biTrung('Khoản hoàn này đã được chốt không hoàn, không khiếu nại được.', 'REFUND_NOT_OVERDUE');
    }
    if (!chuSanTuChoiHoan && !daBaoDaHoan && !['processing', 'not_received', 'escalated'].includes(ht.trangThai)) {
      throw AppError.biTrung(
        ht.trangThai === 'waiting_info'
          ? 'Khoản hoàn này đang do quản trị viên xử lý, bạn chưa cần khiếu nại.'
          : 'Khoản hoàn này đã được chuyển hoặc đã đóng, không cần khiếu nại.', 'REFUND_NOT_OVERDUE');
    }
    if (!chuSanTuChoiHoan && !daBaoDaHoan && !Number(ht.daDuCho)) {
      throw AppError.duLieuKhongHopLe(
        ht.moKhiNao
          ? `Chủ sân còn trong thời gian hoàn tiền. Sau ${ht.moKhiNao} nếu vẫn chưa nhận được tiền, bạn có thể khiếu nại \"Chủ sân chậm hoàn tiền\".`
          : 'Khoản hoàn này chưa có hạn chuyển hoàn (quản trị viên đang xử lý), bạn chưa cần khiếu nại.');
    }
    // Phân loại cuối cùng (app cũ không gửi lý do → suy từ tình trạng khoản hoàn).
    const loaiLuu = phanLoai || (daBaoDaHoan ? 'da_hoan_chua_nhan' : (chuSanTuChoiHoan ? 'tu_choi_hoan_tien' : 'chua_hoan_tien'));
    const [[daCo]] = await ketNoi.query(
      "SELECT MaKhieuNai AS maKhieuNai FROM KhieuNai WHERE MaDatSan=? AND Loai='refund'", [ht.maDatSan]);
    if (daCo) throw AppError.biTrung('Bạn đã khiếu nại việc hoàn tiền của đơn này rồi.');

    const noiDungLuu = lyDo.startsWith('[Hoàn tiền]') ? lyDo : `[Hoàn tiền] ${lyDo}`;
    const gioPhanHoi = await layCauHinhSo(ketNoi, 'complaint_owner_reply_hours', GIO_PHAN_HOI_MAC_DINH);
    const [ketQua] = await ketNoi.query(
      `INSERT INTO KhieuNai (MaDatSan, MaKhachHang, MaChuSan, MaCoSo, Loai, PhanLoai, MaHoanTien, GiaiDoan, NoiDung, HanPhanHoi)
       VALUES (?,?,?,?,'refund',?,?,'after_cancel',?, NOW() + INTERVAL ? HOUR)`,
      [ht.maDatSan, maKhachHang, ht.maChuSan, ht.maCoSo, loaiLuu,
        ht.maHoanTien, noiDungLuu, gioPhanHoi]);
    const maKhieuNai = ketQua.insertId;
    const maHienThi = maKhieuNaiHienThi(maKhieuNai);
    const tienHoan = dinhDangTien(ht.soTien);
    // Cùng một khối thông tin gửi chủ sân và Admin: ngày giờ, mã khiếu nại, mã đơn, tên khách, lý do.
    const chiTiet = `Ngày giờ khiếu nại: ${ht.luc}. Mã khiếu nại: ${maHienThi}. Mã đơn: ${ht.maDon}. `
      + `Khách: ${ht.tenKhach}. Cơ sở: ${ht.tenCoSo} (${ht.tenSan}). Số tiền cần hoàn: ${tienHoan}. `
      + `Lý do: ${rutGonVanBan(lyDo, 170)}`;
    const thamChieu = { loaiThamChieu: 'complaint', maThamChieu: maKhieuNai };

    await guiThongBao(ketNoi, {
      maNguoiDung: maKhachHang, loai: 'complaint_received', tieuDe: 'Đã gửi khiếu nại về hoàn tiền',
      noiDung: `Khiếu nại ${maHienThi} về đơn ${ht.maDon} đã được gửi tới chủ sân và quản trị viên. `
        + 'Bạn sẽ nhận thông báo khi có kết quả.',
      ...thamChieu, khoa: `complaint_sent:${maKhieuNai}`,
    });
    await guiThongBao(ketNoi, {
      maNguoiDung: ht.maChuSan, loai: 'complaint_received',
      tieuDe: daBaoDaHoan ? `Khách báo chưa nhận được tiền bạn đã hoàn - ${maHienThi}` : `Khách khiếu nại về hoàn tiền - ${maHienThi}`,
      noiDung: `${chiTiet} ${chuSanTuChoiHoan ? 'Bạn đã từ chối hoàn khoản này; quản trị viên sẽ xem xét. '
        : (daBaoDaHoan ? 'Bạn đã báo hoàn kèm ảnh chứng từ; quản trị viên sẽ đối chiếu chứng từ. Nếu chuyển sai tài khoản/số tiền, hãy chuyển lại ngay. ' : 'Vui lòng chuyển khoản hoàn và tải ảnh chứng từ ngay. ')}`
        + 'Nếu quản trị viên xác nhận khiếu nại đúng, bạn sẽ bị tính 1 lần vi phạm (cảnh cáo; đủ 3 lần sẽ bị khoá tài khoản).',
      ...thamChieu, khoa: `complaint_owner:${maKhieuNai}`,
    });
    await guiChoQuanTri(ketNoi, {
      loai: 'complaint_received', tieuDe: `Khiếu nại hoàn tiền (${PHAN_LOAI[loaiLuu].nhan}) - ${maHienThi}`,
      noiDung: chuSanTuChoiHoan ? `${chiTiet} Chủ sân đã TỪ CHỐI hoàn, lý do: ${rutGonVanBan(ht.lyDoTuChoi || '(không ghi)', 150)}` : chiTiet,
      ...thamChieu, khoa: `complaint_admin:${maKhieuNai}`,
    });
    await nhatKy.ghiNhatKy(ketNoi, {
      maNguoiThucHien: maKhachHang, hanhDong: 'khieu_nai_hoan_tien', doiTuong: 'KhieuNai', maDoiTuong: maKhieuNai,
      chiTiet: `${maHienThi} - đơn ${ht.maDon} - ${tienHoan}`,
    });
    return {
      maKhieuNai, maKhieuNaiHienThi: maHienThi, trangThai: 'pending', maDatSan: Number(ht.maDatSan),
      phanLoai: loaiLuu,
    };
  });
}

async function lietKeKhieuNaiCuaKhach(maKhachHang) {
  const [cacKhieuNai] = await pool.query(
    `SELECT k.MaKhieuNai AS maKhieuNai, k.Loai AS loai, k.MaDatSan AS maDatSan, d.MaDon AS maDon,
       cs.TenCoSo AS tenCoSo, k.NoiDung AS noiDung, k.TrangThai AS trangThai,
       k.GhiChuQuanTri AS ghiChuQuanTri, k.NgayTao AS ngayTao, k.NgayXuLy AS ngayXuLy,
       k.MaHoanTien AS maHoanTien,
       -- G11.K6: loại vụ việc (hoan_tien | tu_choi_thanh_toan | cham_duyet) để app hiện đúng nhãn
       ${SQL_LOAI_VU_VIEC} AS loaiVuViec, ${SQL_PHAN_LOAI} AS phanLoai
     FROM KhieuNai k JOIN DatSan d ON d.MaDatSan=k.MaDatSan JOIN CoSo cs ON cs.MaCoSo=k.MaCoSo
     WHERE k.MaKhachHang=? AND k.DaXoa=0 ORDER BY k.NgayTao DESC`, [maKhachHang]);
  return cacKhieuNai.map((k) => ({ ...k, maKhieuNaiHienThi: maKhieuNaiHienThi(k.maKhieuNai) }));
}

// ---------------- Chủ sân ----------------
// Khiếu nại gửi tới chủ sân (mới nhất trước). Có hạn phản hồi + thông tin hoàn tiền để chủ sân xử lý ngay.
async function lietKeKhieuNaiCuaChuSan(maChuSan, { trangThai = 'all', gioiHan = 100 } = {}) {
  const gio = await layCauHinhSo(pool, 'complaint_owner_reply_hours', GIO_PHAN_HOI_MAC_DINH);
  const gioKhangNghi = await layCauHinhSo(pool, 'appeal_hours', GIO_KHANG_NGHI_MAC_DINH);
  const [cacKhieuNai] = await pool.query(
    `SELECT k.MaKhieuNai AS maKhieuNai, k.Loai AS loai, k.NoiDung AS noiDung, k.TrangThai AS trangThai,
       k.MucXuLy AS mucXuLy, k.GhiChuQuanTri AS ghiChuQuanTri, k.NgayTao AS ngayTao, k.NgayXuLy AS ngayXuLy,
       k.PhanHoiChuSan AS phanHoiChuSan, k.NgayPhanHoi AS ngayPhanHoi,
       ${SQL_LOAI_VU_VIEC} AS loaiVuViec, ${SQL_PHAN_LOAI} AS phanLoai, -- G11.K6
       (k.NgayTao + INTERVAL ? HOUR) AS hanPhanHoi,
       (k.TrangThai='pending' AND k.PhanHoiChuSan IS NULL AND k.NgayTao + INTERVAL ? HOUR < NOW()) AS quaHanPhanHoi,
       kh.HoTen AS tenKhach, kh.SoDienThoai AS soDienThoaiKhach,
       cs.TenCoSo AS tenCoSo, s.TenSan AS tenSan,
       d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.NgayChoi AS ngay, d.GioBatDau AS gioBatDau,
       d.GioKetThuc AS gioKetThuc, d.TongTien AS tongTien,
       h.MaHoanTien AS maHoanTien, h.SoTien AS soTienHoan, h.TrangThai AS trangThaiHoanTien,
       h.AnhChungTu AS anhChungTuHoan, h.HanHoan AS hanHoan,
       k.BangChungQuanTri AS bangChungQuanTri, g.MaGay AS maGay, g.TrangThai AS trangThaiGay,
       (k.NgayXuLy + INTERVAL ? HOUR) AS hanKhangNghi,
       (k.TrangThai='upheld' AND g.TrangThai='active' AND kn.MaKhangNghi IS NULL
         AND k.NgayXuLy + INTERVAL ? HOUR >= NOW()) AS coTheKhangNghi,
       kn.MaKhangNghi AS maKhangNghi, kn.TrangThai AS trangThaiKhangNghi, kn.GhiChuQuanTri AS ghiChuKhangNghi
     FROM KhieuNai k
       LEFT JOIN Gay g ON g.MaKhieuNai=k.MaKhieuNai
       LEFT JOIN KhangNghi kn ON kn.MaKhieuNai=k.MaKhieuNai
       JOIN DatSan d ON d.MaDatSan=k.MaDatSan
       JOIN San s ON s.MaSan=d.MaSan
       JOIN NguoiDung kh ON kh.MaNguoiDung=k.MaKhachHang
       JOIN CoSo cs ON cs.MaCoSo=k.MaCoSo
       LEFT JOIN HoanTien h ON h.MaHoanTien=k.MaHoanTien
     WHERE k.MaChuSan=? AND k.DaXoa=0 AND (? = 'all' OR k.TrangThai = ?)
     ORDER BY (k.TrangThai='pending') DESC, k.NgayTao DESC LIMIT ?`,
    [gio, gio, gioKhangNghi, gioKhangNghi, maChuSan, trangThai, trangThai, Number(gioiHan)]);
  return cacKhieuNai.map(({ bangChungQuanTri, ...k }) => ({
    ...k,
    bangChung: docBangChung(bangChungQuanTri),
    maKhieuNaiHienThi: maKhieuNaiHienThi(k.maKhieuNai),
    quaHanPhanHoi: !!Number(k.quaHanPhanHoi),
    coTheKhangNghi: !!Number(k.coTheKhangNghi),
  }));
}

// Chủ sân giải trình MỘT lần cho khiếu nại đang chờ. Báo Admin (để xem xét) và khách (biết chủ sân đã phản hồi).
// Với khiếu nại hoàn tiền: giải trình KHÔNG thay cho việc chuyển hoàn — chủ sân vẫn phải tải ảnh chứng từ ở mục Hoàn tiền.
async function phanHoiKhieuNai(maChuSan, maKhieuNai, { noiDung }) {
  return thucHienGiaoDich(async (ketNoi) => {
    const [[kn]] = await ketNoi.query(
      `SELECT k.MaKhieuNai AS maKhieuNai, k.TrangThai AS trangThai, k.PhanHoiChuSan AS daPhanHoi, k.MaKhachHang AS maKhach,
         k.Loai AS loai, d.MaDon AS maDon, d.TenKhach AS tenKhach, cs.TenCoSo AS tenCoSo,
         DATE_FORMAT(NOW(), '%H:%i %d/%m/%Y') AS luc
       FROM KhieuNai k JOIN DatSan d ON d.MaDatSan=k.MaDatSan JOIN CoSo cs ON cs.MaCoSo=k.MaCoSo
       WHERE k.MaKhieuNai=? AND k.MaChuSan=? AND k.DaXoa=0 FOR UPDATE`, [maKhieuNai, maChuSan]);
    if (!kn) throw AppError.khongTimThay('Không tìm thấy khiếu nại');
    if (kn.trangThai !== 'pending') throw AppError.biTrung('Khiếu nại này đã được quản trị viên xử lý, không thể phản hồi thêm.');
    if (kn.daPhanHoi) throw AppError.biTrung('Bạn đã phản hồi khiếu nại này rồi.');
    await ketNoi.query('UPDATE KhieuNai SET PhanHoiChuSan=?, NgayPhanHoi=NOW() WHERE MaKhieuNai=?', [noiDung, maKhieuNai]);
    const maHienThi = maKhieuNaiHienThi(maKhieuNai);
    const tham = { loaiThamChieu: 'complaint', maThamChieu: Number(maKhieuNai) };
    await guiChoQuanTri(ketNoi, {
      loai: 'complaint_received', tieuDe: `Chủ sân đã phản hồi khiếu nại ${maHienThi}`,
      noiDung: `Lúc ${kn.luc}, chủ sân (${kn.tenCoSo}) phản hồi khiếu nại ${maHienThi} của ${kn.tenKhach} về đơn ${kn.maDon}. `
        + `Nội dung: ${rutGonVanBan(noiDung, 220)}`,
      ...tham, khoa: `complaint_reply_admin:${maKhieuNai}`,
    });
    await guiThongBao(ketNoi, {
      maNguoiDung: kn.maKhach, loai: 'complaint_received', tieuDe: `Chủ sân đã phản hồi khiếu nại ${maHienThi}`,
      noiDung: `Chủ sân ${kn.tenCoSo} đã phản hồi về đơn ${kn.maDon}: ${rutGonVanBan(noiDung, 220)} `
        + 'Quản trị viên sẽ xem xét và thông báo kết quả cho bạn.',
      ...tham, khoa: `complaint_reply_khach:${maKhieuNai}`,
    });
    await nhatKy.ghiNhatKy(ketNoi, {
      maNguoiThucHien: maChuSan, hanhDong: 'chu_san_phan_hoi_khieu_nai', doiTuong: 'KhieuNai', maDoiTuong: maKhieuNai,
      chiTiet: rutGonVanBan(noiDung, 200),
    });
    return { maKhieuNai: Number(maKhieuNai), daPhanHoi: true };
  });
}

// ---------------- Admin ----------------
async function lietKeKhieuNai({ trangThai = 'pending', gioiHan = 50 } = {}) {
  const gioPhanHoi = await layCauHinhSo(pool, 'complaint_owner_reply_hours', GIO_PHAN_HOI_MAC_DINH);
  const [cacKhieuNai] = await pool.query(
    `SELECT k.MaKhieuNai AS maKhieuNai, k.Loai AS loai, k.MaHoanTien AS maHoanTien, k.GiaiDoan AS giaiDoan, k.NoiDung AS noiDung,
       k.TrangThai AS trangThai, k.MucXuLy AS mucXuLy, k.GhiChuQuanTri AS ghiChuQuanTri,
       k.BangChungQuanTri AS bangChungQuanTri, g.MaGay AS maGay, g.TrangThai AS trangThaiGay,
       k.NgayTao AS ngayTao, k.NgayXuLy AS ngayXuLy,
       kh.MaNguoiDung AS maKhachHang, kh.HoTen AS tenKhach, kh.SoDienThoai AS soDienThoaiKhach,
       cs.MaCoSo AS maCoSo, cs.TenCoSo AS tenCoSo,
       cu.MaNguoiDung AS maChuSan, cu.HoTen AS tenChuSan, cu.Email AS emailChuSan,
       cu.TrangThai AS trangThaiChuSan, hs.SoLanViPham AS soLanViPham,
       d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.NgayChoi AS ngay, d.GioBatDau AS gioBatDau,
       d.GioKetThuc AS gioKetThuc, d.TongTien AS tongTien, d.TrangThai AS trangThaiDon,
       t.TrangThaiHoanTien AS trangThaiHoanTien, t.SoTienHoan AS soTienHoan,
       -- G11.K6: bằng chứng cho khiếu nại "bị từ chối thanh toán": ảnh chuyển khoản đã bị từ chối (KHÔNG xóa), lý do, số tiền, giờ từ chối
       ${SQL_LOAI_VU_VIEC} AS loaiVuViec, ${SQL_PHAN_LOAI} AS phanLoai, d.NguoiHuy AS nguoiHuyDon, t.SoTien AS soTienDonHang,
       t.LyDoLoi AS lyDoTuChoiThanhToan, t.MaThanhToan AS maThanhToan,
       (SELECT c.Anh FROM ChungTuThanhToan c WHERE c.MaThanhToan=t.MaThanhToan AND c.KetQua='rejected'
          ORDER BY c.MaChungTu DESC LIMIT 1) AS anhChungTuUrl,
       (SELECT c.NgayDuyet FROM ChungTuThanhToan c WHERE c.MaThanhToan=t.MaThanhToan AND c.KetQua='rejected'
          ORDER BY c.MaChungTu DESC LIMIT 1) AS thoiDiemTuChoi,
       k.PhanHoiChuSan AS phanHoiChuSan, k.NgayPhanHoi AS ngayPhanHoi,
       (k.NgayTao + INTERVAL ? HOUR) AS hanPhanHoi,
       (k.TrangThai='pending' AND k.PhanHoiChuSan IS NULL AND k.NgayTao + INTERVAL ? HOUR < NOW()) AS quaHanPhanHoi,
       ht.TrangThai AS trangThaiKhoanHoan, ht.AnhChungTu AS anhChungTuHoan, ht.HanHoan AS hanHoan,
       -- Chi tiết khoản hoàn để Admin đối chiếu ảnh chứng từ hoàn (ai hoàn, lúc nào, bao nhiêu, vào tài khoản nào, vì sao từ chối)
       ht.SoTien AS soTienKhoanHoan, ht.VaiTroHoan AS vaiTroHoan, ht.NgayHoan AS ngayHoan,
       ht.NgayKhachXacNhan AS ngayKhachXacNhan, ht.SoLanChuaNhan AS soLanChuaNhan, ht.GhiChuKhach AS ghiChuKhachHoan,
       ht.LyDoTuChoi AS lyDoTuChoiHoan, ht.NgayTuChoi AS ngayTuChoiHoan,
       ht.TenNganHang AS tenNganHangHoan, ht.SoTaiKhoan AS soTaiKhoanHoan, ht.ChuTaiKhoan AS chuTaiKhoanHoan
     FROM KhieuNai k
       JOIN DatSan d ON d.MaDatSan=k.MaDatSan
       JOIN NguoiDung kh ON kh.MaNguoiDung=k.MaKhachHang
       JOIN NguoiDung cu ON cu.MaNguoiDung=k.MaChuSan
       JOIN CoSo cs ON cs.MaCoSo=k.MaCoSo
       LEFT JOIN HoSoChuSan hs ON hs.MaNguoiDung=k.MaChuSan
       LEFT JOIN ThanhToan t ON t.MaDatSan=CASE
         WHEN d.MaLichCoDinh IS NULL THEN COALESCE(d.MaNhomDat, d.MaDatSan)
         ELSE (SELECT MIN(d2.MaDatSan) FROM DatSan d2 WHERE d2.MaLichCoDinh=d.MaLichCoDinh)
       END
       LEFT JOIN HoanTien ht ON ht.MaHoanTien=k.MaHoanTien
       LEFT JOIN Gay g ON g.MaKhieuNai=k.MaKhieuNai
     WHERE k.DaXoa=0 AND (? = 'all' OR k.TrangThai = ?)
     ORDER BY k.NgayTao ASC LIMIT ?`,
    [gioPhanHoi, gioPhanHoi, trangThai, trangThai, Number(gioiHan)]);
  // Ảnh chứng từ chuyển khoản: mọi lần khách gửi của thanh toán (kể cả ảnh đã bị từ chối), mới nhất trước.
  // Nhiều khiếu nại có thể chung 1 thanh toán (đơn nhiều sân) nên mỗi thanh toán chỉ đọc 1 lần.
  const choChungTu = new Map();
  for (const muc of cacKhieuNai) {
    if (muc.maThanhToan && !choChungTu.has(muc.maThanhToan)) {
      choChungTu.set(muc.maThanhToan, chungTuService.layChungTu(pool, muc.maThanhToan, { goc: 'admin' }));
    }
  }
  await Promise.all(choChungTu.values());
  return Promise.all(cacKhieuNai.map(async ({
    bangChungQuanTri, soTienKhoanHoan, vaiTroHoan, ngayHoan, ngayKhachXacNhan, soLanChuaNhan, ghiChuKhachHoan,
    lyDoTuChoiHoan, ngayTuChoiHoan, tenNganHangHoan, soTaiKhoanHoan, chuTaiKhoanHoan, ...muc
  }) => ({
    ...muc,
    bangChung: docBangChung(bangChungQuanTri),
    maKhieuNaiHienThi: maKhieuNaiHienThi(muc.maKhieuNai),
    quaHanPhanHoi: !!Number(muc.quaHanPhanHoi),
    soLanViPham: Number(muc.soLanViPham || 0),
    soLanConLaiTruocKhiKhoa: Math.max(SO_LAN_KHOA - Number(muc.soLanViPham || 0), 0),
    chungTu: muc.maThanhToan ? await choChungTu.get(muc.maThanhToan) : [],
    // null khi khiếu nại không gắn khoản hoàn nào
    khoanHoan: muc.maHoanTien ? {
      maHoanTien: muc.maHoanTien, trangThai: muc.trangThaiKhoanHoan, soTien: soTienKhoanHoan,
      anhChungTuUrl: muc.anhChungTuHoan || null, vaiTroHoan: vaiTroHoan || null, ngayHoan: ngayHoan || null,
      hanHoan: muc.hanHoan || null, ngayKhachXacNhan: ngayKhachXacNhan || null,
      soLanChuaNhan: Number(soLanChuaNhan || 0), ghiChuKhach: ghiChuKhachHoan || null,
      lyDoTuChoi: lyDoTuChoiHoan || null, ngayTuChoi: ngayTuChoiHoan || null,
      tenNganHang: tenNganHangHoan || null, soTaiKhoan: soTaiKhoanHoan || null, chuTaiKhoan: chuTaiKhoanHoan || null,
    } : null,
  })));
}

async function xuLyKhieuNai(maQuanTri, maKhieuNai, { quyetDinh, ghiChu }, cacAnhBangChung = []) {
  const bangChung = cacAnhBangChung.map((tep) => `/tep-tai-len/${tep.filename}`);
  return thucHienGiaoDich(async (ketNoi) => {
    const [[khieuNai]] = await ketNoi.query(
      `SELECT k.MaKhieuNai AS maKhieuNai, k.TrangThai AS trangThai, k.MaKhachHang AS maKhachHang,
         k.MaChuSan AS maChuSan, k.MaDatSan AS maDatSan, k.Loai AS loai, k.PhanLoai AS phanLoai, k.MaHoanTien AS maHoanTien,
         d.MaDon AS maDon, d.TrangThai AS trangThaiDon, d.NguoiHuy AS nguoiHuy, cs.TenCoSo AS tenCoSo
       FROM KhieuNai k JOIN DatSan d ON d.MaDatSan=k.MaDatSan JOIN CoSo cs ON cs.MaCoSo=k.MaCoSo
       WHERE k.MaKhieuNai=? AND k.DaXoa=0 FOR UPDATE`, [maKhieuNai]);
    if (!khieuNai) throw AppError.khongTimThay('Không tìm thấy khiếu nại');
    if (khieuNai.trangThai !== 'pending') throw AppError.biTrung('Khiếu nại này đã được xử lý');

    // G11.K3: khiếu nại `service` của đơn bị CHỦ SÂN từ chối thanh toán → chấp nhận = gậy + buộc hoàn 100%.
    // Nhận biết bằng trạng thái đơn/thanh toán (không dựa tiền tố nội dung). Khóa ThanhToan TRƯỚC khi đụng hồ sơ chủ sân/gậy.
    let khoanHoanMoi = null;
    // G14: khiếu nại 'khac' (Lý do khác) không buộc hoàn 100% dù đơn tình cờ do chủ sân hủy.
    if (quyetDinh === 'upheld' && khieuNai.loai === 'service' && khieuNai.phanLoai !== 'khac'
      && khieuNai.trangThaiDon === 'cancelled' && khieuNai.nguoiHuy === 'owner') {
      const [[tt]] = await ketNoi.query(
        `SELECT t.MaThanhToan AS maThanhToan, t.MaDatSan AS maDatSanThanhToan, t.SoTien AS soTien, t.TrangThai AS trangThai
         FROM DatSan d JOIN ThanhToan t ON t.MaDatSan=CASE
           WHEN d.MaLichCoDinh IS NULL THEN COALESCE(d.MaNhomDat, d.MaDatSan)
           ELSE (SELECT MIN(d2.MaDatSan) FROM DatSan d2 WHERE d2.MaLichCoDinh=d.MaLichCoDinh)
         END
         WHERE d.MaDatSan=? FOR UPDATE`, [khieuNai.maDatSan]);
      if (tt && tt.trangThai === 'failed') {
        const [[daCoHoan]] = await ketNoi.query('SELECT MaHoanTien AS ma FROM HoanTien WHERE MaThanhToan=? LIMIT 1', [tt.maThanhToan]);
        if (daCoHoan) {
          throw AppError.biTrung('Đơn này đã có khoản hoàn tiền, không tạo thêm khoản hoàn thứ hai.', 'REFUND_EXISTS');
        }
        const hoanTien = await hoanTienService.taoYeuCauHoan(ketNoi, {
          maThanhToan: tt.maThanhToan, maDatSan: tt.maDatSanThanhToan, loai: 'owner_cancel', soTien: tt.soTien, tyLe: 100,
          lyDo: 'Admin chấp nhận khiếu nại: chủ sân từ chối thanh toán',
        });
        if (hoanTien) {
          // Q24: hạn hoàn = refund_grace_hours (mặc định 24 giờ) kể từ lúc Admin chấp nhận, như nhánh khiếu nại hoàn tiền.
          const phutHan = (await layCauHinhSo(ketNoi, 'refund_grace_hours', GIO_HAN_HOAN_LAI_MAC_DINH)) * 60;
          await ketNoi.query('UPDATE HoanTien SET HanHoan=NOW() + INTERVAL ? MINUTE WHERE MaHoanTien=?', [phutHan, hoanTien.maHoanTien]);
          await ketNoi.query('UPDATE KhieuNai SET MaHoanTien=? WHERE MaKhieuNai=?', [hoanTien.maHoanTien, maKhieuNai]);
          const [[h]] = await ketNoi.query(
            "SELECT DATE_FORMAT(HanHoan, '%H:%i %d/%m/%Y') AS han FROM HoanTien WHERE MaHoanTien=?", [hoanTien.maHoanTien]);
          khoanHoanMoi = { maHoanTien: Number(hoanTien.maHoanTien), soTienPhaiHoan: Number(hoanTien.soTien), hanHoan: h.han };
        }
      }
    }

    // G17.E: bỏ chặn REFUND_ALREADY_RECEIVED (khách không còn nút "Đã nhận lại"). Admin tự đối chiếu ảnh chứng từ hoàn trước khi chấp nhận.

    let mucXuLy = 'none';
    let soLanViPham = null;
    let maGay = null;
    if (quyetDinh === 'upheld') {
      // Khoá hồ sơ chủ sân để hai admin xử lý cùng lúc không đếm sai.
      await ketNoi.query('SELECT MaNguoiDung FROM HoSoChuSan WHERE MaNguoiDung=? FOR UPDATE', [khieuNai.maChuSan]);
      // Gậy chỉ được cộng khi khiếu nại được chấp nhận (mỗi khiếu nại tối đa 1 gậy — UNIQUE MaKhieuNai).
      const [themGay] = await ketNoi.query(
        "INSERT INTO Gay (MaChuSan, MaKhieuNai, TrangThai) VALUES (?, ?, 'active')", [khieuNai.maChuSan, maKhieuNai]);
      maGay = themGay.insertId;
      soLanViPham = await demGayHieuLuc(ketNoi, khieuNai.maChuSan);
      mucXuLy = xacDinhMucXuLy(soLanViPham);
      await ketNoi.query(
        'UPDATE HoSoChuSan SET SoLanViPham=? WHERE MaNguoiDung=?', [soLanViPham, khieuNai.maChuSan]);
    }
    await ketNoi.query(
      `UPDATE KhieuNai SET TrangThai=?, GhiChuQuanTri=?, BangChungQuanTri=?, MucXuLy=?, MaQuanTri=?, NgayXuLy=NOW()
       WHERE MaKhieuNai=?`,
      [quyetDinh, ghiChu, bangChung.length ? JSON.stringify(bangChung) : null, mucXuLy, maQuanTri, maKhieuNai]);
    await nhatKy.ghiNhatKy(ketNoi, {
      maNguoiThucHien: maQuanTri, hanhDong: quyetDinh === 'upheld' ? 'chap_nhan_khieu_nai' : 'bac_bo_khieu_nai',
      doiTuong: 'KhieuNai', maDoiTuong: maKhieuNai, chiTiet: ghiChu,
      truoc: { trangThai: 'pending' },
      sau: { trangThai: quyetDinh, mucXuLy, maGay, soLanViPham, bangChung, maHoanTien: khoanHoanMoi?.maHoanTien ?? null },
    });

    if (mucXuLy === 'banned') {
      await ketNoi.query(
        "UPDATE NguoiDung SET TrangThai='locked', LyDoKhoa=? WHERE MaNguoiDung=?",
        [lyDoKhoaTuDong(), khieuNai.maChuSan]);
      // Đang trong giao dịch → ngắt trễ để lệnh khóa kịp commit (G8.0).
      ngatKetNoiNguoiDung(khieuNai.maChuSan, { troMs: 1000 });
      await ketNoi.query("UPDATE CoSo SET TrangThai='hidden' WHERE MaChuSan=? AND TrangThai='active'", [khieuNai.maChuSan]);
      await nhatKy.ghiNhatKy(ketNoi, {
        maNguoiThucHien: maQuanTri, hanhDong: 'khoa_tai_khoan', doiTuong: 'NguoiDung', maDoiTuong: khieuNai.maChuSan,
        chiTiet: `Đủ ${SO_LAN_KHOA} khiếu nại hợp lệ`,
      });
    }

    // Khiếu nại hoàn tiền được chấp nhận: chủ sân phải hoàn trong hạn mới (mặc định 24 giờ), báo cho chủ sân.
    let hanHoanMoi = null;
    if (quyetDinh === 'upheld' && khieuNai.loai === 'refund' && khieuNai.maHoanTien) {
      // G9.C2: tính bằng phút (refund_grace_hours × 60) để cùng đơn vị với HanHoan ở hoanTienService.
      const phut = (await layCauHinhSo(ketNoi, 'refund_grace_hours', GIO_HAN_HOAN_LAI_MAC_DINH)) * 60;
      // G17.E: khiếu nại da_hoan_chua_nhan được chấp nhận → khoản `refunded` quay lại `processing` (chủ sân phải chuyển lại + ảnh chứng từ mới):
      // NgayHoan=NULL, SoLanChuaNhan+1 (khoá thông báo hoàn lần sau). Ảnh chứng từ cũ giữ để Admin đối chiếu; chủ sân tải ảnh mới sẽ ghi đè.
      // Thứ tự SET quan trọng: MySQL gán từ trái sang phải nên TrangThai phải đứng CUỐI (các biểu thức trước còn đọc được 'refunded').
      const [capNhat] = await ketNoi.query(
        `UPDATE HoanTien SET SoLanChuaNhan=SoLanChuaNhan + IF(TrangThai='refunded',1,0), NgayHoan=IF(TrangThai='refunded',NULL,NgayHoan),
           HanHoan=NOW() + INTERVAL ? MINUTE, NgayNhacHan=NULL,
           TrangThai=IF(TrangThai IN ('escalated','declined','refunded'),'processing',TrangThai)
         WHERE MaHoanTien=? AND TrangThai IN ('processing','not_received','escalated','declined','refunded')`, [phut, khieuNai.maHoanTien]);
      if (capNhat.affectedRows) {
        const moiHoan = await hoanTienService.layTheoMa(ketNoi, khieuNai.maHoanTien);
        if (moiHoan) await hoanTienService.dongBoThanhToan(ketNoi, moiHoan); // cột cũ ThanhToan: refunded → processing, NgayHoan NULL
        // Hạn mới → nhắc mốc và báo quá hạn (escalated) được phép chạy lại từ đầu (G9.C5).
        const maHT = khieuNai.maHoanTien;
        await giaiPhongKhoaNhac(ketNoi, `refund_expiring:${maHT}:`);
        await giaiPhongKhoaNhac(ketNoi, `refund_escalated:${maHT}:`);
        await giaiPhongKhoaNhac(ketNoi, `refund_escalated_khach:${maHT}`, { chinhXac: true });
        await giaiPhongKhoaNhac(ketNoi, `refund_escalated_chu_san:${maHT}`, { chinhXac: true });
        const [[h]] = await ketNoi.query(
          "SELECT DATE_FORMAT(HanHoan, '%H:%i %d/%m/%Y') AS han FROM HoanTien WHERE MaHoanTien=?", [khieuNai.maHoanTien]);
        hanHoanMoi = h.han;
      }
    }

    // Báo khách kết quả.
    await guiThongBao(ketNoi, {
      maNguoiDung: khieuNai.maKhachHang,
      loai: 'complaint_resolved',
      tieuDe: quyetDinh === 'upheld' ? 'Khiếu nại được chấp nhận' : 'Khiếu nại đã được xem xét',
      noiDung: quyetDinh === 'upheld'
        ? (khoanHoanMoi
          ? `Quản trị viên xác nhận khiếu nại của bạn về đơn ${khieuNai.maDon} là đúng. Chủ sân phải hoàn 100% = ${dinhDangTien(khoanHoanMoi.soTienPhaiHoan)} `
            + `trước ${khoanHoanMoi.hanHoan}. Vui lòng nhập tài khoản nhận hoàn trong chi tiết đơn.`
          : `Quản trị viên xác nhận khiếu nại của bạn về đơn ${khieuNai.maDon} là đúng và đã xử lý chủ sân.`)
        : `Quản trị viên đã xem xét khiếu nại về đơn ${khieuNai.maDon} nhưng chưa thấy vi phạm.`
          + ` Lý do: ${ghiChu}`,
      loaiThamChieu: 'complaint',
      maThamChieu: Number(maKhieuNai),
      khoa: `complaint_resolved:${maKhieuNai}`,
    });
    // Báo chủ sân mức xử lý.
    const gioKhangNghi = await layCauHinhSo(ketNoi, 'appeal_hours', GIO_KHANG_NGHI_MAC_DINH);
    const noiDungPhu = ` Lý do của quản trị viên: ${ghiChu}`
      + (quyetDinh === 'upheld' ? ` Bạn có thể kháng nghị 1 lần trong ${gioKhangNghi} giờ.` : '')
      + (hanHoanMoi ? ` Bạn phải chuyển hoàn và tải ảnh chứng từ trước ${hanHoanMoi}.` : '')
      + (khoanHoanMoi
        ? ` Bạn phải hoàn 100% = ${dinhDangTien(khoanHoanMoi.soTienPhaiHoan)} cho khách trước ${khoanHoanMoi.hanHoan} (mục Hoàn tiền, kèm ảnh chứng từ).`
        : '');
    if (mucXuLy === 'warning') {
      await guiThongBao(ketNoi, {
        maNguoiDung: khieuNai.maChuSan,
        loai: 'owner_warning',
        tieuDe: 'Cảnh cáo',
        noiDung: `Khiếu nại về đơn ${khieuNai.maDon} (${khieuNai.tenCoSo}) đã được xác nhận. `
          + `Đây là lần vi phạm thứ 1/${SO_LAN_KHOA}. Vui lòng tuân thủ quy định đặt sân và hoàn tiền.${noiDungPhu}`,
        loaiThamChieu: 'complaint',
        maThamChieu: Number(maKhieuNai),
        khoa: `owner_warning:${maKhieuNai}`,
      });
    } else if (mucXuLy === 'severe_warning') {
      await guiThongBao(ketNoi, {
        maNguoiDung: khieuNai.maChuSan,
        loai: 'owner_warning',
        tieuDe: 'Cảnh cáo nghiêm trọng - sắp bị khoá tài khoản',
        noiDung: `Khiếu nại về đơn ${khieuNai.maDon} (${khieuNai.tenCoSo}) đã được xác nhận. `
          + `Đây là lần vi phạm thứ 2/${SO_LAN_KHOA}. Chỉ cần thêm 1 lần nữa, tài khoản và cơ sở của bạn sẽ bị khoá.${noiDungPhu}`,
        loaiThamChieu: 'complaint',
        maThamChieu: Number(maKhieuNai),
        khoa: `owner_warning:${maKhieuNai}`,
      });
    } else if (mucXuLy === 'banned') {
      await guiThongBao(ketNoi, {
        maNguoiDung: khieuNai.maChuSan,
        loai: 'owner_banned',
        tieuDe: 'Tài khoản đã bị khoá',
        noiDung: `Bạn đã có ${SO_LAN_KHOA} khiếu nại được xác nhận. Tài khoản chủ sân và các cơ sở đã bị khoá.${noiDungPhu}`,
        loaiThamChieu: 'complaint',
        maThamChieu: Number(maKhieuNai),
        khoa: `owner_banned:${maKhieuNai}`,
      });
    }
    return {
      maKhieuNai: Number(maKhieuNai),
      trangThai: quyetDinh,
      mucXuLy,
      soLanViPham,
      maGay,
      bangChung,
      daKhoaChuSan: mucXuLy === 'banned',
      // G11.K3: khoản hoàn 100% buộc chủ sân hoàn (chỉ khi chấp nhận khiếu nại đơn bị từ chối thanh toán).
      maHoanTien: khoanHoanMoi?.maHoanTien ?? null,
      soTienPhaiHoan: khoanHoanMoi?.soTienPhaiHoan ?? null,
      hanHoan: khoanHoanMoi?.hanHoan ?? null,
    };
  });
}

// ---------------- Kháng nghị (G5.5) ----------------
// Số gậy hiệu lực của chủ sân → ghi lại HoSoChuSan.SoLanViPham (cột tính sẵn).
async function dongBoSoLanViPham(ketNoi, maChuSan) {
  const so = await demGayHieuLuc(ketNoi, maChuSan);
  await ketNoi.query('UPDATE HoSoChuSan SET SoLanViPham=? WHERE MaNguoiDung=?', [so, maChuSan]);
  return so;
}

// Số ảnh bằng chứng kháng nghị: KHÔNG bắt buộc (0–5 ảnh).
const TOI_DA_ANH_KHANG_NGHI = 5;

// Chủ sân kháng nghị MỘT lần quyết định chấp nhận khiếu nại, trong appeal_hours kể từ lúc Admin xử lý.
// Kèm tối đa 5 ảnh bằng chứng, có thể không đính kèm (`KhangNghi.BangChung` = JSON mảng đường dẫn ảnh).
async function khangNghiKhieuNai(maChuSan, maKhieuNai, { noiDung }, cacAnhBangChung = []) {
  if (cacAnhBangChung.length > TOI_DA_ANH_KHANG_NGHI) {
    throw AppError.duLieuKhongHopLe(`Chỉ đính kèm tối đa ${TOI_DA_ANH_KHANG_NGHI} ảnh bằng chứng.`);
  }
  const bangChung = cacAnhBangChung.map((tep) => `/tep-tai-len/${tep.filename}`);
  const gio = await layCauHinhSo(pool, 'appeal_hours', GIO_KHANG_NGHI_MAC_DINH);
  return thucHienGiaoDich(async (ketNoi) => {
    const [[kn]] = await ketNoi.query(
      `SELECT k.MaKhieuNai AS maKhieuNai, k.TrangThai AS trangThai, k.MaKhachHang AS maKhach, d.MaDon AS maDon,
         cs.TenCoSo AS tenCoSo, g.MaGay AS maGay, g.TrangThai AS trangThaiGay,
         (k.NgayXuLy + INTERVAL ? HOUR >= NOW()) AS conHan
       FROM KhieuNai k JOIN DatSan d ON d.MaDatSan=k.MaDatSan JOIN CoSo cs ON cs.MaCoSo=k.MaCoSo
         LEFT JOIN Gay g ON g.MaKhieuNai=k.MaKhieuNai
       WHERE k.MaKhieuNai=? AND k.MaChuSan=? AND k.DaXoa=0 FOR UPDATE`, [gio, maKhieuNai, maChuSan]);
    if (!kn) throw AppError.khongTimThay('Không tìm thấy khiếu nại');
    if (kn.trangThai !== 'upheld' || !kn.maGay) throw AppError.biTrung('Chỉ kháng nghị được khiếu nại đã bị chấp nhận (có gậy).', 'APPEAL_NOT_ALLOWED');
    const [[daCo]] = await ketNoi.query('SELECT MaKhangNghi FROM KhangNghi WHERE MaKhieuNai=?', [maKhieuNai]);
    if (daCo) throw AppError.biTrung('Bạn đã kháng nghị khiếu nại này rồi (mỗi khiếu nại một lần).', 'APPEAL_ALREADY_SENT');
    if (!Number(kn.conHan)) throw new AppError(400, `Đã quá hạn kháng nghị (${gio} giờ kể từ lúc quản trị viên xử lý).`, 'APPEAL_EXPIRED');
    if (kn.trangThaiGay !== 'active') throw AppError.biTrung('Gậy này không còn hiệu lực để kháng nghị.', 'APPEAL_NOT_ALLOWED');

    const [them] = await ketNoi.query(
      'INSERT INTO KhangNghi (MaKhieuNai, MaGay, MaChuSan, NoiDung, BangChung) VALUES (?,?,?,?,?)',
      [maKhieuNai, kn.maGay, maChuSan, noiDung, JSON.stringify(bangChung)]);
    await ketNoi.query("UPDATE Gay SET TrangThai='appealed' WHERE MaGay=?", [kn.maGay]);
    await nhatKy.ghiNhatKy(ketNoi, {
      maNguoiThucHien: maChuSan, hanhDong: 'khang_nghi_khieu_nai', doiTuong: 'KhieuNai', maDoiTuong: maKhieuNai,
      chiTiet: noiDung, truoc: { trangThaiGay: 'active' },
      sau: { trangThaiGay: 'appealed', maKhangNghi: them.insertId, soAnhBangChung: bangChung.length },
    });
    const maHienThi = maKhieuNaiHienThi(maKhieuNai);
    await guiChoQuanTri(ketNoi, {
      loai: 'complaint_received', tieuDe: `Chủ sân kháng nghị khiếu nại ${maHienThi}`,
      noiDung: `Chủ sân (${kn.tenCoSo}) kháng nghị quyết định về khiếu nại ${maHienThi} (đơn ${kn.maDon}). Nội dung: ${rutGonVanBan(noiDung, 250)}`,
      loaiThamChieu: 'complaint', maThamChieu: Number(maKhieuNai), khoa: `appeal_admin:${maKhieuNai}`,
    });
    return { maKhangNghi: them.insertId, maKhieuNai: Number(maKhieuNai), trangThai: 'pending', bangChung };
  });
}

async function lietKeKhangNghi({ trangThai = 'pending', gioiHan = 50 } = {}) {
  const [cacDong] = await pool.query(
    `SELECT kn.MaKhangNghi AS maKhangNghi, kn.MaKhieuNai AS maKhieuNai, kn.MaGay AS maGay, kn.NoiDung AS noiDung,
       kn.TrangThai AS trangThai, kn.GhiChuQuanTri AS ghiChuQuanTri, kn.NgayTao AS ngayTao, kn.NgayXuLy AS ngayXuLy,
       kn.BangChung AS bangChungKhangNghi,
       k.NoiDung AS noiDungKhieuNai, k.GhiChuQuanTri AS lyDoQuyetDinh, k.BangChungQuanTri AS bangChungQuanTri,
       k.Loai AS loaiKhieuNai, k.PhanHoiChuSan AS phanHoiChuSan, g.TrangThai AS trangThaiGay,
       cu.MaNguoiDung AS maChuSan, cu.HoTen AS tenChuSan, cs.TenCoSo AS tenCoSo, d.MaDon AS maDon,
       -- G9.C9: để Admin biết khách đã nhận tiền hoàn chưa trước khi chấp nhận kháng nghị.
       ht.MaHoanTien AS maHoanTien, ht.TrangThai AS trangThaiHoanTien, ht.NgayKhachXacNhan AS ngayKhachXacNhan,
       ht.AnhChungTu AS anhChungTuHoan
     FROM KhangNghi kn
       JOIN KhieuNai k ON k.MaKhieuNai=kn.MaKhieuNai
       LEFT JOIN HoanTien ht ON ht.MaHoanTien=k.MaHoanTien
       JOIN Gay g ON g.MaGay=kn.MaGay
       JOIN NguoiDung cu ON cu.MaNguoiDung=kn.MaChuSan
       JOIN CoSo cs ON cs.MaCoSo=k.MaCoSo
       JOIN DatSan d ON d.MaDatSan=k.MaDatSan
     WHERE k.DaXoa=0 AND (? = 'all' OR kn.TrangThai = ?) ORDER BY kn.NgayTao ASC LIMIT ?`, [trangThai, trangThai, Number(gioiHan)]);
  // G9.C9: `bangChung` = ảnh chủ sân đính kèm kháng nghị; ảnh Admin đính kèm khi xử lý khiếu nại đổi tên `bangChungQuanTri`.
  return cacDong.map(({ bangChungQuanTri, bangChungKhangNghi, ...d }) => ({
    ...d,
    bangChung: docBangChung(bangChungKhangNghi),
    bangChungQuanTri: docBangChung(bangChungQuanTri),
    maKhieuNaiHienThi: maKhieuNaiHienThi(d.maKhieuNai),
  }));
}

// Admin xét kháng nghị: accepted → thu hồi gậy (revoked, không tính vào SoLanViPham); rejected → gậy active lại.
// Không tự mở khóa tài khoản đã bị khóa do đủ 3 gậy: trả `canMoKhoaTaiKhoan` để Admin tự quyết (có nhật ký).
async function xuLyKhangNghi(maQuanTri, maKhangNghi, { quyetDinh, ghiChu }) {
  return thucHienGiaoDich(async (ketNoi) => {
    const [[kn]] = await ketNoi.query(
      `SELECT kn.MaKhangNghi AS maKhangNghi, kn.TrangThai AS trangThai, kn.MaGay AS maGay, kn.MaKhieuNai AS maKhieuNai,
         kn.MaChuSan AS maChuSan, d.MaDon AS maDon, k.Loai AS loaiKhieuNai, k.MaHoanTien AS maHoanTien,
         ht.TrangThai AS trangThaiHoanTien, ht.NgayKhachXacNhan AS ngayKhachXacNhan, ht.AnhChungTu AS anhChungTuHoan
       FROM KhangNghi kn JOIN KhieuNai k ON k.MaKhieuNai=kn.MaKhieuNai JOIN DatSan d ON d.MaDatSan=k.MaDatSan
         LEFT JOIN HoanTien ht ON ht.MaHoanTien=k.MaHoanTien
       WHERE kn.MaKhangNghi=? AND k.DaXoa=0 FOR UPDATE`, [maKhangNghi]);
    if (!kn) throw AppError.khongTimThay('Không tìm thấy kháng nghị');
    if (kn.trangThai !== 'pending') throw AppError.biTrung('Kháng nghị này đã được xử lý');
    // G9.C9 + G17.E: kháng nghị khiếu nại hoàn tiền chỉ được CHẤP NHẬN khi có ảnh chứng từ hoàn của khoản đó
    // (bỏ nhánh "khách đã bấm Đã nhận" vì app không còn nút này). Khiếu nại `service` không có khoản hoàn → không áp điều kiện này.
    if (quyetDinh === 'accepted' && kn.loaiKhieuNai === 'refund' && kn.maHoanTien && !kn.anhChungTuHoan) {
      throw AppError.biTrung(
        'Chưa thể chấp nhận kháng nghị: chưa có ảnh chứng từ hoàn tiền của khoản này.',
        'APPEAL_REFUND_NOT_CONFIRMED');
    }
    await ketNoi.query('SELECT MaNguoiDung FROM HoSoChuSan WHERE MaNguoiDung=? FOR UPDATE', [kn.maChuSan]);
    const chapNhan = quyetDinh === 'accepted';
    await ketNoi.query(
      'UPDATE KhangNghi SET TrangThai=?, GhiChuQuanTri=?, MaQuanTri=?, NgayXuLy=NOW() WHERE MaKhangNghi=?',
      [quyetDinh, ghiChu, maQuanTri, maKhangNghi]);
    if (chapNhan) {
      await ketNoi.query(
        "UPDATE Gay SET TrangThai='revoked', NgayThuHoi=NOW(), LyDoThuHoi=?, MaQuanTriThuHoi=? WHERE MaGay=?",
        [ghiChu, maQuanTri, kn.maGay]);
    } else {
      await ketNoi.query("UPDATE Gay SET TrangThai='active' WHERE MaGay=?", [kn.maGay]);
    }
    // G11.K4: gậy thu hồi → khoản hoàn sinh từ khiếu nại `service` (đơn bị từ chối thanh toán) CHƯA chuyển thì chốt `declined`.
    let daChotKhoanHoan = false;
    if (chapNhan && kn.loaiKhieuNai === 'service' && kn.maHoanTien) {
      daChotKhoanHoan = await hoanTienService.chotKhongHoanKhiThuHoiPhat(
        ketNoi, kn.maHoanTien, `Kháng nghị của chủ sân được chấp nhận: ${ghiChu}`);
    }
    const soLanViPham = await dongBoSoLanViPham(ketNoi, kn.maChuSan);
    const [[tk]] = await ketNoi.query('SELECT TrangThai AS trangThai, LyDoKhoa AS lyDoKhoa FROM NguoiDung WHERE MaNguoiDung=?', [kn.maChuSan]);
    const canMoKhoaTaiKhoan = chapNhan && tk?.trangThai === 'locked' && soLanViPham < SO_LAN_KHOA;
    await nhatKy.ghiNhatKy(ketNoi, {
      maNguoiThucHien: maQuanTri, hanhDong: chapNhan ? 'thu_hoi_gay' : 'bac_khang_nghi',
      doiTuong: 'KhieuNai', maDoiTuong: kn.maKhieuNai, chiTiet: ghiChu,
      truoc: { trangThaiGay: 'appealed' }, sau: { trangThaiGay: chapNhan ? 'revoked' : 'active', soLanViPham, maKhangNghi: Number(maKhangNghi) },
    });
    await guiThongBao(ketNoi, {
      maNguoiDung: kn.maChuSan, loai: 'complaint_resolved',
      tieuDe: chapNhan ? 'Kháng nghị được chấp nhận' : 'Kháng nghị bị bác',
      noiDung: chapNhan
        ? `Gậy từ khiếu nại đơn ${kn.maDon} đã được thu hồi. Lý do: ${ghiChu}`
        : `Kháng nghị về khiếu nại đơn ${kn.maDon} bị bác, gậy được giữ nguyên. Lý do: ${ghiChu}`,
      loaiThamChieu: 'complaint', maThamChieu: Number(kn.maKhieuNai), khoa: `appeal_resolved:${maKhangNghi}`,
    });
    return { maKhangNghi: Number(maKhangNghi), trangThai: quyetDinh, soLanViPham, canMoKhoaTaiKhoan, daChotKhoanHoan };
  });
}

// ---------------- Thu hồi khiếu nại (G9.D3) ----------------
// Admin "xoá" một khiếu nại đã xử lý nhầm (hoặc còn chờ). Xoá MỀM (KhieuNai.DaXoa=1) vì Gay.MaKhieuNai có FK + CHK_Gay_Nguon.
// - Khiếu nại `upheld`: gậy (Gay) → revoked, tính lại SoLanViPham, kháng nghị đang chờ → cancelled.
// - Chủ sân đang bị khoá CHỈ do đủ gậy (LyDoKhoa đúng chuỗi tự động) mà gậy hiệu lực nay < SO_LAN_KHOA → tự mở khoá,
//   cơ sở `hidden` do khoá được bật lại qua kichHoatCoSoNeuSanSang. Khoá tay bởi Admin (lý do khác) giữ nguyên.
// - Báo chủ sân + khách, ghi NhatKyHeThong. Không hoàn tác được các việc phụ của lần khoá cũ.
async function thuHoiKhieuNai(maQuanTri, maKhieuNai, { lyDo }) {
  return thucHienGiaoDich(async (ketNoi) => {
    const [[kn]] = await ketNoi.query(
      `SELECT k.MaKhieuNai AS maKhieuNai, k.TrangThai AS trangThai, k.MaKhachHang AS maKhachHang,
         k.MaChuSan AS maChuSan, k.DaXoa AS daXoa, k.Loai AS loai, k.MaHoanTien AS maHoanTien,
         d.MaDon AS maDon, cs.TenCoSo AS tenCoSo
       FROM KhieuNai k JOIN DatSan d ON d.MaDatSan=k.MaDatSan JOIN CoSo cs ON cs.MaCoSo=k.MaCoSo
       WHERE k.MaKhieuNai=? FOR UPDATE`, [maKhieuNai]);
    if (!kn) throw AppError.khongTimThay('Không tìm thấy khiếu nại');
    if (Number(kn.daXoa)) throw AppError.biTrung('Khiếu nại này đã được thu hồi trước đó.', 'COMPLAINT_ALREADY_DELETED');

    // Khoá hồ sơ chủ sân trước (cùng thứ tự với xuLyKhieuNai/xuLyKhangNghi) để các thao tác gậy không chạy song song.
    await ketNoi.query('SELECT MaNguoiDung FROM HoSoChuSan WHERE MaNguoiDung=? FOR UPDATE', [kn.maChuSan]);
    const soLanTruoc = await demGayHieuLuc(ketNoi, kn.maChuSan);

    let daThuHoiGay = false;
    let trangThaiGayTruoc = null;
    if (kn.trangThai === 'upheld') {
      const [[gay]] = await ketNoi.query(
        'SELECT MaGay AS maGay, TrangThai AS trangThai FROM Gay WHERE MaKhieuNai=? FOR UPDATE', [maKhieuNai]);
      if (gay) {
        trangThaiGayTruoc = gay.trangThai;
        if (gay.trangThai !== 'revoked') { // đã thu hồi qua kháng nghị rồi thì không làm lại
          await ketNoi.query(
            "UPDATE Gay SET TrangThai='revoked', NgayThuHoi=NOW(), LyDoThuHoi=?, MaQuanTriThuHoi=? WHERE MaGay=?",
            [`Thu hồi khiếu nại: ${lyDo}`.slice(0, 500), maQuanTri, gay.maGay]);
          daThuHoiGay = true;
        }
      }
    }
    // G11.K4: khiếu nại `service` đã chấp nhận có khoản hoàn buộc chủ sân (đơn bị từ chối thanh toán) mà chưa chuyển → chốt declined.
    let daChotKhoanHoan = false;
    if (kn.trangThai === 'upheld' && kn.loai === 'service' && kn.maHoanTien) {
      daChotKhoanHoan = await hoanTienService.chotKhongHoanKhiThuHoiPhat(ketNoi, kn.maHoanTien, `Khiếu nại đã bị thu hồi: ${lyDo}`);
    }
    // Kháng nghị chưa xử lý của khiếu nại này không còn đối tượng → huỷ (đã xử lý thì giữ làm lịch sử).
    await ketNoi.query(
      `UPDATE KhangNghi SET TrangThai='cancelled', GhiChuQuanTri=?, MaQuanTri=?, NgayXuLy=NOW()
       WHERE MaKhieuNai=? AND TrangThai='pending'`,
      [`Khiếu nại đã bị thu hồi: ${lyDo}`.slice(0, 500), maQuanTri, maKhieuNai]);

    await ketNoi.query(
      'UPDATE KhieuNai SET DaXoa=1, NgayXoa=NOW(), LyDoXoa=?, MaQuanTriXoa=? WHERE MaKhieuNai=?',
      [lyDo, maQuanTri, maKhieuNai]);

    const soLanViPham = await dongBoSoLanViPham(ketNoi, kn.maChuSan);

    // Tự mở khoá khi tài khoản chỉ bị khoá do đủ gậy và nay không còn đủ.
    let daMoKhoaChuSan = false;
    let soCoSoBatLai = 0;
    if (daThuHoiGay && soLanViPham < SO_LAN_KHOA) {
      const [[tk]] = await ketNoi.query(
        'SELECT TrangThai AS trangThai, LyDoKhoa AS lyDoKhoa FROM NguoiDung WHERE MaNguoiDung=? FOR UPDATE', [kn.maChuSan]);
      if (tk?.trangThai === 'locked' && tk.lyDoKhoa === lyDoKhoaTuDong()) {
        await ketNoi.query("UPDATE NguoiDung SET TrangThai='active', LyDoKhoa=NULL WHERE MaNguoiDung=?", [kn.maChuSan]);
        daMoKhoaChuSan = true;
        // Cơ sở bị ẩn lúc khoá (`hidden`): bật lại nếu đủ điều kiện hiển thị (sân hoạt động + bảng giá + chủ sân đã duyệt).
        const [cacCoSoAn] = await ketNoi.query(
          "SELECT MaCoSo AS maCoSo FROM CoSo WHERE MaChuSan=? AND TrangThai='hidden'", [kn.maChuSan]);
        for (const { maCoSo } of cacCoSoAn) await sanCoSo.kichHoatCoSoNeuSanSang(ketNoi, maCoSo);
        if (cacCoSoAn.length) {
          const [[dem]] = await ketNoi.query(
            `SELECT COUNT(*) AS so FROM CoSo WHERE MaCoSo IN (${cacCoSoAn.map(() => '?').join(',')}) AND TrangThai='active'`,
            cacCoSoAn.map((c) => c.maCoSo));
          soCoSoBatLai = Number(dem.so);
        }
      }
    }

    const maHienThi = maKhieuNaiHienThi(maKhieuNai);
    await nhatKy.ghiNhatKy(ketNoi, {
      maNguoiThucHien: maQuanTri, hanhDong: 'thu_hoi_khieu_nai', doiTuong: 'KhieuNai', maDoiTuong: maKhieuNai,
      chiTiet: lyDo,
      truoc: { trangThai: kn.trangThai, trangThaiGay: trangThaiGayTruoc, soLanViPham: soLanTruoc },
      sau: { daXoa: true, daThuHoiGay, soLanViPham, daMoKhoaChuSan, soCoSoBatLai },
    });

    const tham = { loaiThamChieu: 'complaint', maThamChieu: Number(maKhieuNai) };
    await guiThongBao(ketNoi, {
      maNguoiDung: kn.maChuSan, loai: 'complaint_resolved',
      tieuDe: `Khiếu nại ${maHienThi} đã được thu hồi`,
      noiDung: `Quản trị viên đã thu hồi khiếu nại ${maHienThi} về đơn ${kn.maDon} (${kn.tenCoSo}).`
        + (daThuHoiGay ? ` Lần vi phạm tương ứng đã được gỡ (hiện còn ${soLanViPham}/${SO_LAN_KHOA}).` : '')
        + ` Lý do: ${lyDo}`,
      ...tham, khoa: `complaint_revoked_owner:${maKhieuNai}`,
    });
    if (daMoKhoaChuSan) {
      await guiThongBao(ketNoi, {
        maNguoiDung: kn.maChuSan, loai: 'system', tieuDe: 'Tài khoản đã được mở khoá',
        noiDung: 'Khiếu nại dẫn tới việc khoá tài khoản đã bị thu hồi, nên tài khoản chủ sân được mở khoá.'
          + (soCoSoBatLai ? ` ${soCoSoBatLai} cơ sở đã hiển thị lại cho khách.` : ''),
        ...tham, khoa: `owner_unlocked_by_revoke:${maKhieuNai}`,
      });
    }
    await guiThongBao(ketNoi, {
      maNguoiDung: kn.maKhachHang, loai: 'complaint_resolved',
      tieuDe: `Khiếu nại ${maHienThi} đã bị thu hồi`,
      noiDung: `Quản trị viên đã thu hồi khiếu nại ${maHienThi} của bạn về đơn ${kn.maDon}. Lý do: ${lyDo}`,
      ...tham, khoa: `complaint_revoked_khach:${maKhieuNai}`,
    });

    return { maKhieuNai: Number(maKhieuNai), daThuHoi: daThuHoiGay, soLanViPham, daMoKhoaChuSan, daChotKhoanHoan };
  });
}

// Admin đặt/gỡ "khóa nhận đặt mới" cho chủ sân: chặn khách đặt MỚI, lịch đã đặt giữ nguyên (không tự hủy).
async function datKhoaDatMoi(maQuanTri, maChuSan, { khoa, lyDo }) {
  return thucHienGiaoDich(async (ketNoi) => {
    const [[hs]] = await ketNoi.query('SELECT KhoaDatMoi AS khoa FROM HoSoChuSan WHERE MaNguoiDung=? FOR UPDATE', [maChuSan]);
    if (!hs) throw AppError.khongTimThay('Không tìm thấy chủ sân');
    if (!!hs.khoa === khoa) throw AppError.biTrung(khoa ? 'Chủ sân đã đang bị khóa nhận đặt mới.' : 'Chủ sân không bị khóa nhận đặt mới.');
    await ketNoi.query('UPDATE HoSoChuSan SET KhoaDatMoi=? WHERE MaNguoiDung=?', [khoa ? 1 : 0, maChuSan]);
    await nhatKy.ghiNhatKy(ketNoi, {
      maNguoiThucHien: maQuanTri, hanhDong: khoa ? 'khoa_dat_moi' : 'mo_khoa_dat_moi', doiTuong: 'NguoiDung', maDoiTuong: maChuSan,
      chiTiet: lyDo, truoc: { khoaDatMoi: !!hs.khoa }, sau: { khoaDatMoi: khoa },
    });
    await guiThongBao(ketNoi, {
      maNguoiDung: maChuSan, loai: 'owner_warning',
      tieuDe: khoa ? 'Tạm khóa nhận đặt sân mới' : 'Đã mở lại nhận đặt sân mới',
      noiDung: khoa
        ? `Khách tạm thời không đặt mới được tại cơ sở của bạn; lịch đã đặt vẫn giữ nguyên. Lý do: ${lyDo}`
        : `Cơ sở của bạn đã nhận đặt sân mới trở lại. ${lyDo}`,
      loaiThamChieu: null, maThamChieu: null, khoa: null,
    });
    return { maChuSan: Number(maChuSan), khoaDatMoi: khoa };
  });
}

module.exports = {
  SO_LAN_KHOA, PHAN_LOAI, DANH_SACH_PHAN_LOAI, xacDinhMucXuLy, maKhieuNaiHienThi, guiKhieuNai, guiKhieuNaiHoanTien, lietKeKhieuNaiCuaChuSan, phanHoiKhieuNai, lietKeKhieuNaiCuaKhach, lietKeKhieuNai, xuLyKhieuNai,
  khangNghiKhieuNai, lietKeKhangNghi, xuLyKhangNghi, thuHoiKhieuNai, datKhoaDatMoi,
};
