const { pool, thucHienGiaoDich } = require('../config/db');
const { guiThongBao, guiChoQuanTri, dinhDangTien } = require('../services/notificationService');
const { LY_DO_HUY_QUA_HAN_DUYET } = require('../utils/trangThaiDon');
const { layCauHinhSo, layCauHinhDanhSach } = require('../services/cauHinhService');
const { chonMocNhac } = require('../utils/mocNhac');
const cauHinh = require('../config/env');
const { phatNhieuCapNhatDatSan } = require('../realtime/datSan');
const hoanTienService = require('../services/hoanTienService');
const nhatKy = require('../services/nhatKyService');

// Job nền (G1.1): nhả slot các đợt đặt đã quá hạn giữ chỗ (`HetHanGiuCho < NOW()`).
// - Chỉ đụng đơn `pending_payment` mà thanh toán còn `pending` (khách CHƯA gửi ảnh). Đơn `confirming` / đã gửi ảnh
//   KHÔNG bị job này chạm: chủ sân/Admin còn đang xử lý, chốt hết hạn của chúng do paymentService.chotHetHan quyết định.
// - Đợt = nhóm `MaNhomDat` (đặt nhiều sân/khung giờ) hoặc lịch cố định: mọi đơn con còn `pending_payment` của đợt
//   đó cùng chuyển `expired` trong MỘT giao dịch → slot của tất cả đơn con được giải phóng cùng lúc (SLOT_BAN).
// Giờ so sánh là NOW() máy chủ DB. Các lệnh "lười" ở customerService.hetHanDatSan / paymentService.chotHetHan vẫn
// giữ làm dự phòng khi job chưa chạy kịp.
const SO_DOT_TOI_DA_MOI_LAN = 200;

let dangChay = false;

async function chayMotLan() {
  const ketQua = await thucHienGiaoDich(async (ketNoi) => {
    // Mỗi dòng = 1 đợt quá hạn (đơn đại diện = nơi gắn ThanhToan). Khoá ThanhToan để không giẫm lên lúc khách gửi ảnh.
    const [cacDot] = await ketNoi.query(
      `SELECT t.MaThanhToan AS maThanhToan, d.MaDatSan AS maDatSan, d.MaLichCoDinh AS maLichCoDinh,
         d.MaNhomDat AS maNhomDat
       FROM ThanhToan t JOIN DatSan d ON d.MaDatSan=t.MaDatSan
       WHERE t.TrangThai='pending' AND d.TrangThai='pending_payment'
         AND d.HetHanGiuCho IS NOT NULL AND d.HetHanGiuCho<NOW()
       ORDER BY t.MaThanhToan LIMIT ?
       FOR UPDATE`,
      [SO_DOT_TOI_DA_MOI_LAN]);
    if (!cacDot.length) return { soDot: 0, soDon: 0, cacMaDatSan: [] };

    let soDon = 0;
    const cacMaDatSan = [];
    for (const dot of cacDot) {
      // Kiểm lại sau khi đã khoá: ThanhToan có thể vừa chuyển sang confirming ở giao dịch khác.
      const [[hienTai]] = await ketNoi.query(
        'SELECT TrangThai AS trangThai FROM ThanhToan WHERE MaThanhToan=?', [dot.maThanhToan]);
      if (hienTai?.trangThai !== 'pending') continue;

      const [ketQua] = dot.maLichCoDinh
        ? await ketNoi.query(
          `UPDATE DatSan SET TrangThai='expired', NguoiHuy='system', LyDoHuy='Het han thanh toan', NgayHuy=NOW()
           WHERE MaLichCoDinh=? AND TrangThai='pending_payment'`, [dot.maLichCoDinh])
        : await ketNoi.query(
          `UPDATE DatSan SET TrangThai='expired', NguoiHuy='system', LyDoHuy='Het han thanh toan', NgayHuy=NOW()
           WHERE COALESCE(MaNhomDat, MaDatSan)=? AND MaLichCoDinh IS NULL AND TrangThai='pending_payment'`,
          [dot.maNhomDat ?? dot.maDatSan]);
      await ketNoi.query(
        "UPDATE ThanhToan SET TrangThai='expired' WHERE MaThanhToan=? AND TrangThai='pending'", [dot.maThanhToan]);
      if (dot.maLichCoDinh) {
        await ketNoi.query(
          `UPDATE LichCoDinh lc SET TrangThai='ended'
           WHERE lc.MaLichCoDinh=? AND lc.TrangThai='active'
             AND NOT EXISTS (SELECT 1 FROM DatSan d WHERE d.MaLichCoDinh=lc.MaLichCoDinh
                             AND d.TrangThai IN ('pending_payment','confirmed','checked_in'))`,
          [dot.maLichCoDinh]);
      }
      soDon += ketQua.affectedRows;
      const [ids] = await ketNoi.query('SELECT MaDatSan FROM DatSan WHERE COALESCE(MaLichCoDinh,COALESCE(MaNhomDat,MaDatSan))=? OR MaLichCoDinh=?', [dot.maLichCoDinh || dot.maNhomDat || dot.maDatSan, dot.maLichCoDinh || 0]);
      cacMaDatSan.push(...ids.map(x => Number(x.MaDatSan)));
    }
    return { soDot: cacDot.length, soDon, cacMaDatSan };
  });
  await phatNhieuCapNhatDatSan(ketQua.cacMaDatSan);
  const { cacMaDatSan, ...congKhai } = ketQua;
  return congKhai;
}

// G6.1: nhắc SẮP hết hạn (mỗi mốc hạn chỉ nhắc 1 lần nhờ KhoaChongTrung có kèm mốc hạn; hạn đổi → nhắc lại).
//  - Khách: còn ≤ hold_reminder_minutes là hết HetHanGiuCho (chưa gửi ảnh chuyển khoản).
//  - Chủ sân: nhắc theo mốc confirm_reminder_steps (60/30/20/10/5, G11.J1) trước HanXacNhan (khách đã gửi ảnh, chờ xác nhận).
async function nhacSapHetHan() {
  const phutGiu = await layCauHinhSo(pool, 'hold_reminder_minutes', 5);
  let soThongBao = 0;

  const [cacGiuCho] = await pool.query(
    `SELECT t.MaThanhToan AS maThanhToan, d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.MaKhachHang AS maKhachHang,
       cs.TenCoSo AS tenCoSo, UNIX_TIMESTAMP(d.HetHanGiuCho) AS moc,
       GREATEST(CEIL(TIMESTAMPDIFF(SECOND, NOW(), d.HetHanGiuCho) / 60), 1) AS conPhut
     FROM ThanhToan t JOIN DatSan d ON d.MaDatSan=t.MaDatSan
       JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
     WHERE t.TrangThai='pending' AND d.TrangThai='pending_payment' AND d.MaKhachHang IS NOT NULL
       AND d.HetHanGiuCho > NOW() AND d.HetHanGiuCho <= NOW() + INTERVAL ? MINUTE LIMIT 200`, [phutGiu]);
  for (const g of cacGiuCho) {
    await guiThongBao(pool, {
      maNguoiDung: g.maKhachHang, loai: 'hold_expiring',
      tieuDe: 'Sắp hết hạn giữ chỗ',
      noiDung: `Đơn ${g.maDon} tại ${g.tenCoSo} sẽ bị hủy sau khoảng ${g.conPhut} phút nếu bạn chưa thanh toán. Hãy chuyển khoản và gửi ảnh ngay.`,
      loaiThamChieu: 'booking', maThamChieu: g.maDatSan, khoa: `hold_expiring:${g.maThanhToan}:${g.moc}`,
    });
    soThongBao += 1;
  }

  // G9.C4 + G11.J1/J5: nhắc chủ sân theo MỐC (confirm_reminder_steps, mặc định 60/30/20/10/5; mức dài 2 giờ đủ 5 mốc,
  // mức giữa 30' còn 20/10/5, mức gấp 15' còn 10/5 vì mốc lớn hơn hoặc bằng tổng hạn bị bỏ). Mỗi lượt chọn mốc nhỏ nhất s thoả conPhut <= s; chống trùng bằng KhoaChongTrung
  // '<loai>:<maThanhToan>:<s>'. Quá hạn duyệt: huyDonQuaHanDuyet (G11.J4) tự hủy đơn, nhả sân, chủ sân phải hoàn 100%.
  const cacMocXacNhan = await layCauHinhDanhSach(pool, 'confirm_reminder_steps', [60, 30, 20, 10, 5]);
  const [cacXacNhan] = await pool.query(
    `SELECT t.MaThanhToan AS maThanhToan, d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.TenKhach AS tenKhach,
       cs.MaChuSan AS maChuSan, cs.TenCoSo AS tenCoSo,
       GREATEST(CEIL(TIMESTAMPDIFF(SECOND, NOW(), t.HanXacNhan) / 60), 1) AS conPhut,
       TIMESTAMPDIFF(MINUTE, t.NgayGuiAnh, t.HanXacNhan) AS tongHanPhut
     FROM ThanhToan t JOIN DatSan d ON d.MaDatSan=t.MaDatSan
       JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
     WHERE t.TrangThai='confirming' AND t.HanXacNhan > NOW() AND t.HanXacNhan <= NOW() + INTERVAL ? MINUTE LIMIT 200`,
    [cacMocXacNhan[0]]);
  for (const x of cacXacNhan) {
    const moc = chonMocNhac(Number(x.conPhut), cacMocXacNhan, x.tongHanPhut === null ? null : Number(x.tongHanPhut));
    if (moc === null) continue;
    await guiThongBao(pool, {
      maNguoiDung: x.maChuSan, loai: 'confirm_expiring',
      tieuDe: 'Sắp hết hạn xác nhận thanh toán',
      noiDung: `Đơn ${x.maDon} của ${x.tenKhach} tại ${x.tenCoSo} còn khoảng ${x.conPhut} phút để xác nhận hoặc từ chối thanh toán. `
        + 'Quá hạn đơn sẽ tự hủy và bạn phải hoàn 100% cho khách.',
      loaiThamChieu: 'payment', maThamChieu: x.maDatSan, khoa: `confirm_expiring:${x.maThanhToan}:${moc}`,
    });
    soThongBao += 1;
  }

  // G11.J4/J5: bỏ nhánh "quá hạn duyệt → báo Admin, sân vẫn giữ". Quá hạn nay do huyDonQuaHanDuyet tự hủy đơn + báo chủ sân/khách.
  return { soThongBao };
}

// G11.J4 (thay G9.C3/C4 phần "quá hạn duyệt: sân vẫn giữ"): chủ sân không duyệt kịp `ThanhToan.HanXacNhan` → hệ thống TỰ HỦY.
//  - Chọn ThanhToan `confirming` có HanXacNhan <= NOW() (giờ DB). Mỗi đợt xử lý trong 1 giao dịch, khóa ThanhToan rồi DatSan cùng đợt,
//    KIỂM LẠI sau khi khóa: chủ sân/Admin vừa duyệt hoặc từ chối (không còn `confirming`) hay khách vừa check-in (CheckIn của đợt;
//    check-in sẽ tự xác nhận đơn) thì bỏ qua, không hủy. Idempotent: chạy lại không thấy đợt đã chuyển `late_payment`.
//  - Kết quả: DatSan còn `pending_payment` của đợt → `cancelled` (NguoiHuy='system', LyDoHuy='Qua han duyet', NgayHuy=NOW(), HetHanGiuCho=NULL
//    → slot nhả vì chỉ pending_payment/confirmed/checked_in là bận); LichCoDinh → `cancelled`; ThanhToan → `late_payment` (giữ ảnh,
//    LyDoLoi='Chu san khong duyet kip han'); HoanTien 100% loại `owner_cancel` (hạn refund_deadline_minutes_owner_cancel = 30', Q18),
//    số tiền = ThanhToan.SoTien (tổng khách đã chuyển của đợt); ảnh chứng từ khách gửi được giữ nguyên làm bằng chứng.
//  - Thông báo (J5c/d) + nhật ký `tu_huy_qua_han_duyet` trong cùng giao dịch; realtime phát sau commit.
//  - chotDonQuaGioChoi giữ làm lưới an toàn (đơn đã cancelled không còn là pending_payment nên bị bỏ qua).
async function huyDonQuaHanDuyet() {
  const ketQua = await thucHienGiaoDich(async (ketNoi) => {
    const [cacUngVien] = await ketNoi.query(
      `SELECT t.MaThanhToan AS maThanhToan FROM ThanhToan t JOIN DatSan d ON d.MaDatSan=t.MaDatSan
       WHERE t.TrangThai='confirming' AND d.TrangThai='pending_payment' AND t.HanXacNhan IS NOT NULL AND t.HanXacNhan <= NOW()
       ORDER BY t.MaThanhToan LIMIT ?`, [SO_DOT_TOI_DA_MOI_LAN]);
    const cacMaDatSan = [];
    let soDot = 0;
    for (const { maThanhToan } of cacUngVien) {
      // Khóa ThanhToan trước, rồi các DatSan cùng đợt (cùng thứ tự với duyệt/từ chối/check-in để không deadlock).
      const [[tt]] = await ketNoi.query(
        `SELECT t.TrangThai AS trangThai, t.SoTien AS soTien, (t.HanXacNhan <= NOW()) AS daQuaHan,
           d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.MaKhachHang AS maKhachHang, d.MaLichCoDinh AS maLichCoDinh,
           d.MaNhomDat AS maNhomDat, cs.MaChuSan AS maChuSan, cs.TenCoSo AS tenCoSo
         FROM ThanhToan t JOIN DatSan d ON d.MaDatSan=t.MaDatSan
           JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
         WHERE t.MaThanhToan=? FOR UPDATE`, [maThanhToan]);
      if (!tt || tt.trangThai !== 'confirming' || !Number(tt.daQuaHan)) continue;
      const cungDot = tt.maLichCoDinh
        ? { sql: 'MaLichCoDinh=?', thamSo: [tt.maLichCoDinh] }
        : { sql: 'MaLichCoDinh IS NULL AND COALESCE(MaNhomDat, MaDatSan)=?', thamSo: [tt.maNhomDat ?? tt.maDatSan] };
      const [cacDon] = await ketNoi.query(
        `SELECT MaDatSan AS maDatSan, TrangThai AS trangThai FROM DatSan WHERE ${cungDot.sql} FOR UPDATE`, cungDot.thamSo);
      if (cacDon.some((don) => don.trangThai !== 'pending_payment' && don.trangThai !== 'cancelled' && don.trangThai !== 'expired')) continue; // đã có buổi xác nhận/check-in → không đụng
      if (!cacDon.some((don) => don.trangThai === 'pending_payment')) continue;
      const [[daCheckIn]] = await ketNoi.query(
        `SELECT COUNT(*) AS so FROM CheckIn c JOIN DatSan x ON x.MaDatSan=c.MaDatSan
         WHERE ${cungDot.sql.replace(/\b(MaLichCoDinh|MaNhomDat|MaDatSan)\b/g, 'x.$1')}`, cungDot.thamSo);
      if (Number(daCheckIn.so) > 0) continue;

      await ketNoi.query(
        `UPDATE DatSan SET TrangThai='cancelled', NguoiHuy='system', LyDoHuy=?, NgayHuy=NOW(), HetHanGiuCho=NULL
         WHERE ${cungDot.sql} AND TrangThai='pending_payment'`, [LY_DO_HUY_QUA_HAN_DUYET, ...cungDot.thamSo]);
      if (tt.maLichCoDinh) {
        await ketNoi.query("UPDATE LichCoDinh SET TrangThai='cancelled' WHERE MaLichCoDinh=?", [tt.maLichCoDinh]);
      }
      await ketNoi.query(
        `UPDATE ThanhToan SET TrangThai='late_payment', LyDoLoi='Chu san khong duyet kip han'
         WHERE MaThanhToan=? AND TrangThai='confirming'`, [maThanhToan]);
      // taoYeuCauHoan đồng bộ luôn ThanhToan.TrangThaiHoanTien='processing' + SoTienHoan (cột cũ cho danh sách/báo cáo).
      const hoanTien = await hoanTienService.taoYeuCauHoan(ketNoi, {
        maThanhToan, maDatSan: tt.maDatSan, loai: 'owner_cancel', soTien: tt.soTien, tyLe: 100,
        lyDo: 'Chủ sân không duyệt thanh toán kịp hạn, hệ thống tự hủy đơn',
        khoaHan: 'auto_cancel', // G17 YC-1: hạn 24 giờ riêng cho đơn tự hủy (không dùng 30' của chủ sân hủy)
      });
      await nhatKy.ghiNhatKy(ketNoi, {
        maNguoiThucHien: null, hanhDong: 'tu_huy_qua_han_duyet', doiTuong: 'ThanhToan', maDoiTuong: maThanhToan,
        chiTiet: `Đơn ${tt.maDon} quá hạn duyệt → tự hủy, nhả sân, chủ sân phải hoàn 100% = ${dinhDangTien(tt.soTien)} (khoản hoàn #${hoanTien?.maHoanTien ?? '-'})`,
      });
      const tham = { loaiThamChieu: 'booking', maThamChieu: tt.maDatSan };
      const soTienChu = dinhDangTien(tt.soTien);
      const hanPhutHoan = await hoanTienService.layHanHoanPhut(ketNoi, 'owner_cancel', 'auto_cancel');
      const hanChu = hoanTienService.dinhDangThoiGianPhut(hanPhutHoan);
      // (c) chủ sân: báo quá hạn (mốc cuối của chuỗi nhắc) + phải hoàn 100% trong hạn ngắn.
      await guiThongBao(ketNoi, {
        maNguoiDung: tt.maChuSan, loai: 'booking_cancelled', tieuDe: 'Đơn đã tự hủy do bạn không duyệt kịp',
        noiDung: `Đơn ${tt.maDon} tại ${tt.tenCoSo} đã tự hủy do bạn không duyệt kịp; bạn phải hoàn 100% = ${soTienChu} trong ${hanChu}. `
          + 'Vui lòng chuyển khoản và tải ảnh chứng từ ở mục Hoàn tiền.',
        loaiThamChieu: 'payment', maThamChieu: tt.maDatSan, khoa: `quaHanDuyet:chu:${maThanhToan}`,
      });
      // (d) khách: được hoàn 100%, nhập tài khoản nhận hoàn (màn chi tiết đơn có sẵn refund_account_sheet).
      await guiThongBao(ketNoi, {
        maNguoiDung: tt.maKhachHang, loai: 'payment_auto_cancelled', tieuDe: 'Đơn đã tự động hủy, bạn được hoàn 100%',
        noiDung: `Đơn ${tt.maDon} tại ${tt.tenCoSo} đã tự động hủy vì chủ sân không duyệt kịp. Bạn sẽ được hoàn 100% = ${soTienChu}; `
          + `chủ sân có ${hanChu} để chuyển. Vui lòng nhập tài khoản nhận hoàn trong chi tiết đơn.`,
        ...tham, khoa: `quaHanDuyet:khach:${maThanhToan}`,
      });
      await guiChoQuanTri(ketNoi, {
        loai: 'refund_requested', tieuDe: 'Đơn tự hủy do chủ sân không duyệt kịp',
        noiDung: `Đơn ${tt.maDon} tại ${tt.tenCoSo} quá hạn duyệt, hệ thống đã tự hủy; chủ sân phải hoàn ${soTienChu} cho khách trong ${hanChu}.`,
        loaiThamChieu: 'payment', maThamChieu: tt.maDatSan, khoa: `quaHanDuyet:admin:${maThanhToan}`,
      });
      cacMaDatSan.push(...cacDon.map((don) => Number(don.maDatSan)));
      soDot += 1;
    }
    return { soDot, cacMaDatSan };
  });
  await phatNhieuCapNhatDatSan(ketQua.cacMaDatSan);
  return { soDot: ketQua.soDot };
}

// G9.C6: chốt đơn đã gửi ảnh mà qua giờ chơi vẫn chưa ai duyệt và khách không check-in.
//  - Điều kiện: ThanhToan `confirming`; đợt thường/nhiều sân: MỌI buổi đã qua GioKetThuc; lịch cố định dùng chung 1 thanh toán:
//    buổi ĐẦU đã qua GioKetThuc. Không có CheckIn nào của đợt (check-in sẽ tự xác nhận đơn, xem qrCheckInService).
//  - Kết quả: DatSan (các buổi còn pending_payment của đợt) → `expired` (NguoiHuy='system'); ThanhToan → `late_payment`;
//    tạo khoản hoàn `late_proof` 100% (khách nhập tài khoản, Admin xử lý). Khách không đến + chủ sân không duyệt → hoàn 100%.
//  - Trước đây KHÔNG nơi nào chạm tới đơn đã gửi ảnh nên đơn treo mãi ở confirming (thiếu sót thật, kế hoạch G9 §12).
async function chotDonQuaGioChoi() {
  const ketQua = await thucHienGiaoDich(async (ketNoi) => {
    const [cacUngVien] = await ketNoi.query(
      `SELECT q.maThanhToan FROM (
         SELECT t.MaThanhToan AS maThanhToan,
           (SELECT IF(d.MaLichCoDinh IS NULL, MAX(TIMESTAMP(x.NgayChoi, x.GioKetThuc)), MIN(TIMESTAMP(x.NgayChoi, x.GioKetThuc)))
            FROM DatSan x
            WHERE x.TrangThai='pending_payment' AND IF(d.MaLichCoDinh IS NULL,
              x.MaLichCoDinh IS NULL AND COALESCE(x.MaNhomDat, x.MaDatSan)=COALESCE(d.MaNhomDat, d.MaDatSan),
              x.MaLichCoDinh=d.MaLichCoDinh)) AS gioChot
         FROM ThanhToan t JOIN DatSan d ON d.MaDatSan=t.MaDatSan
         WHERE t.TrangThai='confirming' AND d.TrangThai='pending_payment'
       ) q WHERE q.gioChot IS NOT NULL AND q.gioChot <= NOW()
       ORDER BY q.maThanhToan LIMIT ?`, [SO_DOT_TOI_DA_MOI_LAN]);
    const cacMaDatSan = [];
    let soDot = 0;
    for (const { maThanhToan } of cacUngVien) {
      // Khoá lại và kiểm lần nữa: chủ sân/Admin có thể vừa duyệt, hoặc khách vừa check-in ở giao dịch khác.
      const [[tt]] = await ketNoi.query(
        `SELECT t.TrangThai AS trangThai, t.SoTien AS soTien, d.MaDatSan AS maDatSan, d.MaDon AS maDon,
           d.MaKhachHang AS maKhachHang, d.MaLichCoDinh AS maLichCoDinh, d.MaNhomDat AS maNhomDat,
           cs.MaChuSan AS maChuSan, cs.TenCoSo AS tenCoSo
         FROM ThanhToan t JOIN DatSan d ON d.MaDatSan=t.MaDatSan
           JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
         WHERE t.MaThanhToan=? FOR UPDATE`, [maThanhToan]);
      if (!tt || tt.trangThai !== 'confirming') continue;
      const cungDot = tt.maLichCoDinh
        ? { sql: 'MaLichCoDinh=?', thamSo: [tt.maLichCoDinh] }
        : { sql: 'MaLichCoDinh IS NULL AND COALESCE(MaNhomDat, MaDatSan)=?', thamSo: [tt.maNhomDat ?? tt.maDatSan] };
      const [[daCheckIn]] = await ketNoi.query(
        `SELECT COUNT(*) AS so FROM CheckIn c JOIN DatSan x ON x.MaDatSan=c.MaDatSan
         WHERE ${cungDot.sql.replace(/\b(MaLichCoDinh|MaNhomDat|MaDatSan)\b/g, 'x.$1')}`, cungDot.thamSo);
      if (Number(daCheckIn.so) > 0) continue;
      const [cacDon] = await ketNoi.query(
        `SELECT MaDatSan AS maDatSan FROM DatSan WHERE ${cungDot.sql}`, cungDot.thamSo);
      await ketNoi.query(
        `UPDATE DatSan SET TrangThai='expired', NguoiHuy='system', NgayHuy=NOW(),
           LyDoHuy='Qua gio choi, chu san chua xac nhan thanh toan'
         WHERE ${cungDot.sql} AND TrangThai='pending_payment'`, cungDot.thamSo);
      await ketNoi.query(
        `UPDATE ThanhToan SET TrangThai='late_payment', TrangThaiHoanTien='waiting_info', SoTienHoan=SoTien,
           LyDoLoi='Qua gio choi, chu san chua xac nhan thanh toan'
         WHERE MaThanhToan=? AND TrangThai='confirming'`, [maThanhToan]);
      await hoanTienService.dongBoHoanTienQuaHan(ketNoi, maThanhToan); // tạo khoản late_proof
      if (tt.maLichCoDinh) {
        await ketNoi.query(
          `UPDATE LichCoDinh lc SET TrangThai='ended'
           WHERE lc.MaLichCoDinh=? AND lc.TrangThai='active'
             AND NOT EXISTS (SELECT 1 FROM DatSan d WHERE d.MaLichCoDinh=lc.MaLichCoDinh
                             AND d.TrangThai IN ('pending_payment','confirmed','checked_in'))`, [tt.maLichCoDinh]);
      }
      await nhatKy.ghiNhatKy(ketNoi, {
        maNguoiThucHien: null, hanhDong: 'chot_don_qua_gio_choi', doiTuong: 'ThanhToan', maDoiTuong: maThanhToan,
        chiTiet: `Đơn ${tt.maDon} qua giờ chơi, chủ sân chưa duyệt, khách không check-in → hết hạn, hoàn 100% (late_proof)`,
      });
      const tham = { loaiThamChieu: 'booking', maThamChieu: tt.maDatSan };
      await guiThongBao(ketNoi, {
        maNguoiDung: tt.maKhachHang, loai: 'booking_cancelled', tieuDe: 'Đơn đã hết hạn, bạn được hoàn 100%',
        noiDung: `Đơn ${tt.maDon} tại ${tt.tenCoSo} đã qua giờ chơi mà chủ sân chưa xác nhận thanh toán nên bị hủy. `
          + 'Bạn được hoàn 100%, vui lòng nhập tài khoản nhận tiền hoàn trong chi tiết đơn.',
        ...tham, khoa: `chot_qua_gio:khach:${maThanhToan}`,
      });
      await guiThongBao(ketNoi, {
        maNguoiDung: tt.maChuSan, loai: 'booking_cancelled', tieuDe: 'Đơn quá giờ chơi chưa duyệt đã tự hủy',
        noiDung: `Đơn ${tt.maDon} tại ${tt.tenCoSo} đã qua giờ chơi mà bạn chưa xác nhận thanh toán, hệ thống đã hủy đơn và hoàn 100% cho khách.`,
        ...tham, khoa: `chot_qua_gio:chu:${maThanhToan}`,
      });
      await guiChoQuanTri(ketNoi, {
        loai: 'refund_requested', tieuDe: 'Đơn quá giờ chơi chưa duyệt, cần hoàn 100%',
        noiDung: `Đơn ${tt.maDon} tại ${tt.tenCoSo} qua giờ chơi mà chủ sân chưa duyệt, khách không check-in. Khoản hoàn late_proof 100% đang chờ xử lý.`,
        loaiThamChieu: 'payment', maThamChieu: tt.maDatSan, khoa: `chot_qua_gio:admin:${maThanhToan}`,
      });
      cacMaDatSan.push(...cacDon.map((don) => Number(don.maDatSan)));
      soDot += 1;
    }
    return { soDot, cacMaDatSan };
  });
  await phatNhieuCapNhatDatSan(ketQua.cacMaDatSan);
  return { soDot: ketQua.soDot };
}

// Chạy định kỳ bằng setInterval (mặc định 1 phút, đổi bằng JOB_HET_HAN_GIU_CHO_PHUT). Không chạy khi NODE_ENV=test.
function batDauJob() {
  if (cauHinh.moiTruong === 'test') return null;
  const chuKyMs = cauHinh.jobHetHanGiuChoPhut * 60 * 1000;
  const luot = async () => {
    if (dangChay) return;
    dangChay = true;
    try {
      const ketQua = await chayMotLan();
      await nhacSapHetHan();
      const tuHuy = await huyDonQuaHanDuyet(); // G11.J4 (trước chotDonQuaGioChoi để đơn quá hạn duyệt được hủy đúng lý do)
      if (tuHuy.soDot) console.log(`[job-het-han-giu-cho] tự hủy ${tuHuy.soDot} đợt quá hạn duyệt → chủ sân hoàn 100%`);
      const chot = await chotDonQuaGioChoi();
      if (chot.soDot) console.log(`[job-het-han-giu-cho] chốt ${chot.soDot} đợt qua giờ chơi chưa duyệt → hoàn 100%`);
      if (ketQua.soDon) console.log(`[job-het-han-giu-cho] ${ketQua.soDot} đợt → ${ketQua.soDon} đơn expired`);
    } catch (loi) {
      console.error('[job-het-han-giu-cho] Lỗi:', loi.message);
    } finally {
      dangChay = false;
    }
  };
  const hen = setInterval(luot, chuKyMs);
  hen.unref();
  luot();
  return hen;
}

module.exports = { chayMotLan, nhacSapHetHan, huyDonQuaHanDuyet, chotDonQuaGioChoi, batDauJob };
