const fs = require('fs/promises');
const { pool, thucHienGiaoDich } = require('../config/db');
const AppError = require('../utils/AppError');
const { taoAnhQrUrl, taoNoiDungQr, layTaiKhoanNhanTheoDatSan } = require('../utils/vietqr');
const { layDuongDanTep, laAnhThat } = require('../middlewares/upload');
const hoanTienService = require('./hoanTienService');
const { guiThongBao, giaiPhongKhoaNhac, dinhDangTien } = require('./notificationService');
const nhatKy = require('./nhatKyService');
const chungTu = require('./chungTuService');

// Luồng thanh toán (không dùng cổng thanh toán tự động):
//  1) khách đặt sân → ThanhToan 'pending', giữ chỗ hold_minutes
//  2) khách quét QR chuyển khoản, chụp màn hình, gửi ảnh → ThanhToan 'confirming' (đợi xác nhận) + thêm 1 dòng
//     ChungTuThanhToan (G2: KHÔNG xoá ảnh cũ, có SHA-256 + giờ chuyển tuỳ chọn). Đơn gửi ảnh được giữ chỗ vô thời hạn
//     (DatSan.HetHanGiuCho=NULL, slot.js coi là đang bận); ThanhToan.HanXacNhan = LEAST(lúc gửi + mức, giờ bắt đầu chơi),
//     mức theo G11.J: còn >24h tới giờ chơi → 2 giờ; 2–24h → 30'; <2h → 15' (đếm thẳng từ lúc gửi ảnh, không lùi theo giờ mở cửa).
//     Quá hạn mà chủ sân chưa duyệt → jobs/hetHanGiuCho.huyDonQuaHanDuyet TỰ HỦY đơn, nhả sân, chủ sân phải hoàn 100% (30').
//  3) chủ sân HOẶC admin xác nhận → ThanhToan 'success' + đơn 'confirmed';
//     hoặc từ chối (kèm lý do) → G11.C1: HỦY LUÔN (DatSan 'cancelled' NguoiHuy='owner' | 'admin' nếu Admin từ chối, ThanhToan 'failed', nhả sân, giữ ảnh; không hoàn tiền)
//  4) quá HanXacNhan mà chưa ai xử lý → job tự hủy + hoàn 100% (G11.J); Admin vẫn xử lý tay được ở tab "Chờ xác nhận / quá hạn"

const PHUT_CHO_XAC_NHAN_MAC_DINH = 30;

// Điều kiện chọn mọi DatSan cùng một đợt thanh toán: lịch cố định có nhiều buổi dùng chung 1 thanh toán;
// đặt nhiều sân/khung giờ (G1) gom các đơn con theo MaNhomDat (đơn lẻ = nhóm 1 dòng).
function dieuKienCungDot(thanhToan) {
  return thanhToan.maLichCoDinh
    ? { sql: 'MaLichCoDinh=?', thamSo: [thanhToan.maLichCoDinh] }
    : { sql: 'COALESCE(MaNhomDat, MaDatSan)=?', thamSo: [thanhToan.maNhomDat ?? thanhToan.maDatSan] };
}

async function layThanhToanCuaKhach(maNguoiDung, maDatSan, ketNoi = pool, khoa = false) {
  const [[thanhToan]] = await ketNoi.query(
    `SELECT t.MaThanhToan AS maThanhToan,
       t.SoTien AS soTien, t.TrangThai AS trangThai, t.NoiDungChuyenKhoan AS noiDungChuyenKhoan,
       t.HanXacNhan AS hanXacNhan,
       d.MaDatSan AS maDatSan, d.MaLichCoDinh AS maLichCoDinh, d.MaNhomDat AS maNhomDat,
       d.MaKhachHang AS maKhachHang, d.TrangThai AS trangThaiDatSan,
       d.HetHanGiuCho AS hetHanGiuCho
     FROM DatSan d JOIN ThanhToan t ON t.MaDatSan=CASE
       WHEN d.MaLichCoDinh IS NULL THEN COALESCE(d.MaNhomDat, d.MaDatSan)
       ELSE (SELECT MIN(d2.MaDatSan) FROM DatSan d2 WHERE d2.MaLichCoDinh=d.MaLichCoDinh)
     END
     WHERE d.MaDatSan=? AND d.MaKhachHang=? ${khoa ? 'FOR UPDATE' : ''}`,
    [maDatSan, maNguoiDung]);
  if (!thanhToan) throw AppError.khongTimThay('Không tìm thấy thanh toán');
  return thanhToan;
}

// Chốt đơn đã quá hạn giữ chỗ (gọi trong giao dịch). Đã gửi ảnh (confirming) → late_payment để admin
// xử lý hoàn tiền nếu khách thật sự đã chuyển; chưa gửi ảnh (pending) → expired.
async function chotHetHan(ketNoi, thanhToan) {
  const cungDot = dieuKienCungDot(thanhToan);
  await ketNoi.query(
    `UPDATE DatSan SET TrangThai='expired' WHERE ${cungDot.sql} AND TrangThai='pending_payment'`,
    cungDot.thamSo);
  if (thanhToan.maLichCoDinh) {
    await ketNoi.query(
      "UPDATE LichCoDinh SET TrangThai='ended' WHERE MaLichCoDinh=?", [thanhToan.maLichCoDinh]);
  }
  if (thanhToan.trangThai === 'confirming') {
    await ketNoi.query(
      `UPDATE ThanhToan SET TrangThai='late_payment', TrangThaiHoanTien='waiting_info',
         SoTienHoan=SoTien, LyDoLoi='Het han giu cho khi chu san chua xac nhan'
       WHERE MaThanhToan=? AND TrangThai='confirming'`,
      [thanhToan.maThanhToan]);
    await hoanTienService.dongBoHoanTienQuaHan(ketNoi, thanhToan.maThanhToan); // G4
  } else {
    await ketNoi.query(
      "UPDATE ThanhToan SET TrangThai='expired' WHERE MaThanhToan=? AND TrangThai='pending'",
      [thanhToan.maThanhToan]);
  }
}

// Còn hạn giữ chỗ không? HetHanGiuCho=NULL = giữ vô thời hạn (khách đã gửi ảnh, đang chờ chủ sân/Admin — G2):
// không bao giờ coi là hết hạn. Chỉ đơn `pending` (chưa gửi ảnh) mới có hạn thật và so với NOW() của DB.
async function conHanGiuCho(ketNoi, thanhToan) {
  if (thanhToan.hetHanGiuCho === null || thanhToan.hetHanGiuCho === undefined) {
    return thanhToan.trangThai === 'confirming';
  }
  const [[hanGiu]] = await ketNoi.query('SELECT ? > NOW() AS conHan', [thanhToan.hetHanGiuCho]);
  return !!Number(hanGiu.conHan);
}

// Kiểm tra đơn còn chờ thanh toán và còn hạn. Hết hạn thì chốt rồi trả cờ (ném lỗi SAU khi commit).
async function kiemTraConHan(ketNoi, thanhToan) {
  if (thanhToan.trangThai === 'success') {
    throw AppError.biTrung('Đơn đã được xác nhận thanh toán');
  }
  if (!['pending', 'confirming'].includes(thanhToan.trangThai)
    || thanhToan.trangThaiDatSan !== 'pending_payment') {
    throw AppError.biTrung('Đơn không còn trong thời hạn chờ thanh toán');
  }
  if (!await conHanGiuCho(ketNoi, thanhToan)) {
    await chotHetHan(ketNoi, thanhToan);
    return false;
  }
  return true;
}

async function layQr(maNguoiDung, maDatSan) {
  const thanhToan = await layThanhToanCuaKhach(maNguoiDung, maDatSan);
  if (!['pending', 'confirming'].includes(thanhToan.trangThai)
    || thanhToan.trangThaiDatSan !== 'pending_payment') {
    throw AppError.biTrung('Đơn không còn trong thời hạn chờ thanh toán');
  }
  if (!await conHanGiuCho(pool, thanhToan)) {
    await thucHienGiaoDich((ketNoi) => chotHetHan(ketNoi, thanhToan));
    throw AppError.biTrung('Thời gian giữ chỗ đã hết hạn');
  }
  const taiKhoan = await layTaiKhoanNhanTheoDatSan(pool, maDatSan);
  return {
    maThanhToan: thanhToan.maThanhToan,
    soTien: Number(thanhToan.soTien),
    noiDungChuyenKhoan: thanhToan.noiDungChuyenKhoan,
    trangThai: thanhToan.trangThai,
    anhQrUrl: taoAnhQrUrl(thanhToan.noiDungChuyenKhoan, Number(thanhToan.soTien), taiKhoan),
    maQr: taoNoiDungQr(thanhToan.noiDungChuyenKhoan, Number(thanhToan.soTien), taiKhoan),
    chuaCauHinhThanhToan: !taiKhoan,
  };
}

// Khách gửi ảnh chuyển khoản. Mã đơn, tên, SĐT, số tiền đã nằm sẵn trong đơn nên chủ sân xem được
// cùng ảnh; không nhận từ client để khỏi bị sửa. Chỉ nhận thêm `thoiDiemChuyen` (giờ trên biên lai, tuỳ chọn).
// G2: mỗi lần gửi thêm 1 dòng ChungTuThanhToan (KHÔNG xoá ảnh cũ); trùng hash với đơn khác KHÔNG bị từ chối
// (cảnh báo chỉ hiện cho chủ sân/Admin, khách không biết).
async function guiAnhChuyenKhoan(maNguoiDung, maDatSan, tep, duLieu = {}) {
  if (!tep) {
    throw AppError.duLieuKhongHopLe('Vui lòng tải ảnh chuyển khoản.', [
      { truong: 'anhChuyenKhoan', thongBao: 'Vui lòng tải ảnh chuyển khoản.' }]);
  }
  try {
    if (!await laAnhThat(tep.path)) {
      throw AppError.duLieuKhongHopLe('Chỉ nhận ảnh JPG, PNG, WEBP.', [
        { truong: 'anhChuyenKhoan', thongBao: 'Chỉ nhận ảnh JPG, PNG, WEBP.' }]);
    }
    const thoiDiemChuyen = chungTu.docThoiDiemChuyen(duLieu?.thoiDiemChuyen);
    const maBamAnh = await chungTu.bamTep(tep.path);
    const duongDanMoi = layDuongDanTep(tep);
    const ketQua = await thucHienGiaoDich(async (ketNoi) => {
      const thanhToan = await layThanhToanCuaKhach(maNguoiDung, maDatSan, ketNoi, true);
      if (!await kiemTraConHan(ketNoi, thanhToan)) return { hetHan: true };
      await chungTu.kiemTraThoiDiemChuyen(ketNoi, thoiDiemChuyen);
      const soAnhTruoc = await chungTu.demChungTu(ketNoi, thanhToan.maThanhToan);
      if (soAnhTruoc >= chungTu.TOI_DA_CHUNG_TU_MOI_DON) {
        throw AppError.biTrung(
          `Bạn đã gửi tối đa ${chungTu.TOI_DA_CHUNG_TU_MOI_DON} ảnh cho đơn này. Vui lòng liên hệ chủ sân.`,
          'PROOF_LIMIT');
      }
      const maChungTu = await chungTu.themChungTu(ketNoi, {
        maThanhToan: thanhToan.maThanhToan,
        soTien: thanhToan.soTien,
        thoiDiemChuyen,
        anh: duongDanMoi,
        maBamAnh,
      });
      const cungDot = dieuKienCungDot(thanhToan);
      const dangCho = thanhToan.trangThai === 'confirming';
      const { han: hanXacNhanMoi, mucHan, phut: soPhutXacNhan } = await chungTu.tinhHanXacNhan(ketNoi, cungDot); // G11.J: 3 mức
      // Gửi lần đầu (pending → confirming): đặt HanXacNhan. Gửi THÊM khi đã confirming: giữ hạn cũ để không kéo dài
      // bằng cách gửi ảnh liên tục (chỉ đặt lại nếu dữ liệu cũ chưa có hạn).
      if (dangCho) {
        await ketNoi.query(
          `UPDATE ThanhToan SET AnhChuyenKhoan=?, NgayGuiAnh=NOW(),
             HanXacNhan=COALESCE(HanXacNhan, ?)
           WHERE MaThanhToan=?`,
          [duongDanMoi, hanXacNhanMoi, thanhToan.maThanhToan]);
      } else {
        await ketNoi.query(
          `UPDATE ThanhToan SET TrangThai='confirming', AnhChuyenKhoan=?, NgayGuiAnh=NOW(),
             HanXacNhan=?,
             LyDoLoi=NULL, MaNguoiXacNhan=NULL, VaiTroXacNhan=NULL
           WHERE MaThanhToan=?`,
          [duongDanMoi, hanXacNhanMoi, thanhToan.maThanhToan]);
        // Chu kỳ chờ duyệt mới (từ G11.C1 chỉ còn lần đầu: chủ sân từ chối = hủy luôn, không còn gửi lại; nhánh này giữ cho dữ liệu cũ): nhắc mốc + báo quá hạn lại từ đầu (G9.C4).
        await giaiPhongKhoaNhac(ketNoi, `confirm_expiring:${thanhToan.maThanhToan}:`);
        await giaiPhongKhoaNhac(ketNoi, `confirm_overdue:${thanhToan.maThanhToan}:`);
      }
      // Đã gửi ảnh → giữ chỗ vô thời hạn (NULL): không bao giờ tự nhả slot chỉ vì chủ sân chậm (slot.js).
      await ketNoi.query(
        `UPDATE DatSan SET HetHanGiuCho=NULL WHERE ${cungDot.sql} AND TrangThai='pending_payment'`,
        cungDot.thamSo);
      // G11.J: báo chủ sân "vừa có đơn" ĐÚNG 1 LẦN (lúc khách gửi ảnh lần đầu của lượt chờ duyệt), kèm hạn duyệt.
      // Gửi thêm ảnh khi đang chờ không báo lại (các mốc nhắc do job nhacSapHetHan lo).
      if (!dangCho) {
        try {
          const [[don]] = await ketNoi.query(
            `SELECT d.MaDon AS maDon, d.TenKhach AS tenKhach, s.TenSan AS tenSan,
               cs.TenCoSo AS tenCoSo, cs.MaChuSan AS maChuSan,
               DATE_FORMAT(t.HanXacNhan, '%H:%i %d/%m') AS hanGio,
               CEIL(TIMESTAMPDIFF(SECOND, NOW(), t.HanXacNhan) / 60) AS conPhut
             FROM DatSan d JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
               JOIN ThanhToan t ON t.MaThanhToan=?
             WHERE d.MaDatSan=?`, [thanhToan.maThanhToan, thanhToan.maDatSan]);
          if (don) {
            await guiThongBao(ketNoi, {
              maNguoiDung: don.maChuSan,
              loai: 'new_booking_for_owner',
              tieuDe: 'Khách đã gửi ảnh chuyển khoản',
              noiDung: `${don.tenKhach} đã chuyển khoản ${dinhDangTien(thanhToan.soTien)} cho ${don.tenSan} - `
                + `${don.tenCoSo} (mã ${don.maDon}). Hạn duyệt: ${don.hanGio} (còn ${hoanTienService.dinhDangThoiGianPhut(Number(don.conPhut))}). `
                + 'Quá hạn đơn sẽ tự hủy và bạn phải hoàn 100% cho khách.',
              loaiThamChieu: 'booking',
              maThamChieu: thanhToan.maDatSan,
              khoa: `anh_chuyen_khoan:${maChungTu}`,
            });
          }
        } catch (loi) {
          console.error('[thong-bao] Không báo được cho chủ sân:', loi.message);
        }
      }
      const [[han]] = await ketNoi.query(
        `SELECT HanXacNhan AS hanXacNhan, TIMESTAMPDIFF(SECOND, NOW(), HanXacNhan) AS conLaiXacNhanGiay,
           UNIX_TIMESTAMP(HanXacNhan) * 1000 AS hanXacNhanEpochMs, ROUND(UNIX_TIMESTAMP(NOW(3)) * 1000) AS gioMayChuEpochMs
         FROM ThanhToan WHERE MaThanhToan=?`, [thanhToan.maThanhToan]);
      return {
        maThanhToan: thanhToan.maThanhToan,
        maChungTu,
        soAnhDaGui: soAnhTruoc + 1,
        hanXacNhan: han.hanXacNhan,
        conLaiXacNhanGiay: han.conLaiXacNhanGiay === null ? null : Math.max(0, Number(han.conLaiXacNhanGiay)),
        hanXacNhanEpochMs: han.hanXacNhanEpochMs === null ? null : Number(han.hanXacNhanEpochMs),
        gioMayChuEpochMs: Number(han.gioMayChuEpochMs),
        mucHanDuyet: mucHan, soPhutXacNhan,
      };
    });
    if (ketQua.hetHan) throw AppError.biTrung('Thời gian giữ chỗ đã hết hạn');
    return {
      maThanhToan: ketQua.maThanhToan,
      trangThaiThanhToan: 'confirming',
      anhChuyenKhoanUrl: duongDanMoi,
      maChungTu: ketQua.maChungTu,
      soAnhDaGui: ketQua.soAnhDaGui,
      hanXacNhan: ketQua.hanXacNhan,
      conLaiXacNhanGiay: ketQua.conLaiXacNhanGiay,
      hanXacNhanEpochMs: ketQua.hanXacNhanEpochMs,
      gioMayChuEpochMs: ketQua.gioMayChuEpochMs,
      mucHanDuyet: ketQua.mucHanDuyet,
      soPhutXacNhan: ketQua.soPhutXacNhan,
      thongBao: 'Đã gửi ảnh chuyển khoản. Vui lòng chờ chủ sân xác nhận.',
    };
  } catch (loi) {
    await fs.unlink(tep.path).catch(() => {}); // gửi thất bại (chưa có dòng chứng từ nào trỏ tới file) → không giữ file mồ côi
    throw loi;
  }
}

// Đơn (+ thanh toán) cần duyệt, khoá để đổi trạng thái. Chủ sân chỉ duyệt đơn thuộc cơ sở của mình;
// admin duyệt được mọi đơn.
async function layThanhToanDeDuyet(ketNoi, maNguoiDung, vaiTro, maDatSan) {
  const laAdmin = vaiTro === 'admin';
  const [[thanhToan]] = await ketNoi.query(
    `SELECT t.MaThanhToan AS maThanhToan, t.MaDatSan AS maDatSanThanhToan, t.TrangThai AS trangThai,
       t.AnhChuyenKhoan AS anhChuyenKhoan, t.SoTien AS soTien,
       d.MaDatSan AS maDatSan, d.MaLichCoDinh AS maLichCoDinh, d.MaNhomDat AS maNhomDat,
       d.TrangThai AS trangThaiDatSan,
       d.MaKhachHang AS maKhachHang, d.MaDon AS maDon, d.NgayChoi AS ngay,
       d.GioBatDau AS gioBatDau, d.GioKetThuc AS gioKetThuc,
       s.TenSan AS tenSan, cs.TenCoSo AS tenCoSo
     FROM DatSan d JOIN San s ON s.MaSan=d.MaSan JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
       JOIN ThanhToan t ON t.MaDatSan=CASE
         WHEN d.MaLichCoDinh IS NULL THEN COALESCE(d.MaNhomDat, d.MaDatSan)
         ELSE (SELECT MIN(d2.MaDatSan) FROM DatSan d2 WHERE d2.MaLichCoDinh=d.MaLichCoDinh)
       END
     WHERE d.MaDatSan=? AND d.Nguon='app' ${laAdmin ? '' : 'AND cs.MaChuSan=?'}
     FOR UPDATE`,
    laAdmin ? [maDatSan] : [maDatSan, maNguoiDung]);
  if (!thanhToan) throw AppError.khongTimThay('Không tìm thấy đơn đặt sân');
  if (thanhToan.trangThai !== 'confirming') {
    const thongBao = {
      success: 'Đơn đã được xác nhận trước đó',
      pending: 'Khách chưa gửi ảnh chuyển khoản',
    }[thanhToan.trangThai] || 'Đơn không còn ở trạng thái chờ xác nhận';
    throw AppError.biTrung(thongBao);
  }
  const cungDot = dieuKienCungDot({
    maLichCoDinh: thanhToan.maLichCoDinh, maNhomDat: thanhToan.maNhomDat, maDatSan: thanhToan.maDatSan });
  const [cacDon] = await ketNoi.query(
    `SELECT TrangThai AS trangThai FROM DatSan WHERE ${cungDot.sql} FOR UPDATE`, cungDot.thamSo);
  if (!cacDon.length || cacDon.some((don) => don.trangThai !== 'pending_payment')) {
    throw AppError.biTrung('Đơn đã hết hạn giữ chỗ hoặc đã bị huỷ');
  }
  return { ...thanhToan, cungDot };
}

// Mọi quyết định duyệt/từ chối của chủ sân HOẶC Admin đều ghi nhật ký (người + vai trò + lý do + thời điểm do DB đặt).
async function ghiNhatKyDuyet(ketNoi, vaiTro, maNguoiDung, hanhDong, maThanhToan, lyDo = null) {
  await nhatKy.ghiNhatKy(ketNoi, {
    maNguoiThucHien: maNguoiDung,
    hanhDong,
    doiTuong: 'ThanhToan',
    maDoiTuong: maThanhToan,
    chiTiet: `[${vaiTro}]${lyDo ? ` ${lyDo}` : ''}`,
  });
}

// Chủ sân/admin xác nhận đã nhận đủ tiền → đơn thành công, khách giữ được sân.
async function xacNhanThanhToan(maNguoiDung, maDatSan, vaiTro = 'owner') {
  return thucHienGiaoDich(async (ketNoi) => {
    const thanhToan = await layThanhToanDeDuyet(ketNoi, maNguoiDung, vaiTro, maDatSan);
    await ketNoi.query(
      `UPDATE ThanhToan SET TrangThai='success', NgayThanhToan=NOW(), LyDoLoi=NULL,
         MaNguoiXacNhan=?, VaiTroXacNhan=?
       WHERE MaThanhToan=?`,
      [maNguoiDung, vaiTro, thanhToan.maThanhToan]);
    await ketNoi.query(
      `UPDATE DatSan SET TrangThai='confirmed', HetHanGiuCho=NULL
       WHERE ${thanhToan.cungDot.sql} AND TrangThai='pending_payment'`,
      thanhToan.cungDot.thamSo);
    await chungTu.chotKetQuaChungTu(ketNoi, thanhToan.maThanhToan, 'accepted', { maNguoiDuyet: maNguoiDung, vaiTro });
    await ghiNhatKyDuyet(ketNoi, vaiTro, maNguoiDung, 'xac_nhan_thanh_toan', thanhToan.maThanhToan);
    // Đơn được duyệt → báo khách giữ sân thành công.
    await guiThongBao(ketNoi, {
      maNguoiDung: thanhToan.maKhachHang,
      loai: 'payment_success',
      tieuDe: 'Chủ sân đã xác nhận đơn của bạn',
      noiDung: `Chủ sân đã xác nhận đơn ${thanhToan.maDon} của bạn đã được thanh toán `
        + `(${dinhDangTien(thanhToan.soTien)}) cho ${thanhToan.tenSan} - ${thanhToan.tenCoSo}. `
        + 'Sân đã được giữ cho bạn.',
      loaiThamChieu: 'booking',
      maThamChieu: thanhToan.maDatSan,
      khoa: `payment_success:${thanhToan.maThanhToan}`,
    });
    return {
      maDatSan: Number(maDatSan),
      maThanhToan: thanhToan.maThanhToan,
      trangThaiThanhToan: 'success',
      trangThaiDatSan: 'confirmed',
      nguoiXacNhan: vaiTro,
    };
  });
}

// G11.C1 (UC-08): không thấy tiền / ảnh sai → chủ sân (hoặc Admin) từ chối kèm lý do (bắt buộc) = HỦY LUÔN, không còn quay về `pending` / giữ chỗ lại.
// Cả đợt: DatSan `pending_payment` → `cancelled` (NguoiHuy='owner', LyDoHuy, NgayHuy=NOW(), nhả slot); LichCoDinh → `cancelled`;
// ThanhToan → `failed` (LyDoLoi = lý do, GIỮ ảnh chuyển khoản); chứng từ → `rejected`. KHÔNG tạo HoanTien (nền tảng không giữ tiền;
// khách đã chuyển thật thì khiếu nại giai đoạn `after_cancel` → Admin xét, chấp nhận thì phạt chủ sân + buộc hoàn, G11.K).
// G11.A4: NguoiHuy = 'owner' khi CHỦ SÂN từ chối, 'admin' khi ADMIN từ chối thay (ENUM đã có 'admin'); chỉ đơn chủ sân từ chối
// mới khiếu nại được (không phạt chủ sân vì quyết định của Admin).
const TIEN_TO_LY_DO_HUY_TU_CHOI = 'Chu san tu choi thanh toan: ';
const TIEN_TO_LY_DO_HUY_TU_CHOI_ADMIN = 'Quan tri vien tu choi thanh toan: ';

async function tuChoiThanhToan(maNguoiDung, maDatSan, lyDo, vaiTro = 'owner') {
  return thucHienGiaoDich(async (ketNoi) => {
    const thanhToan = await layThanhToanDeDuyet(ketNoi, maNguoiDung, vaiTro, maDatSan);
    await ketNoi.query(
      `UPDATE ThanhToan SET TrangThai='failed', LyDoLoi=?, HanXacNhan=NULL,
         MaNguoiXacNhan=?, VaiTroXacNhan=?
       WHERE MaThanhToan=?`,
      [lyDo, maNguoiDung, vaiTro, thanhToan.maThanhToan]);
    await chungTu.chotKetQuaChungTu(ketNoi, thanhToan.maThanhToan, 'rejected', { maNguoiDuyet: maNguoiDung, vaiTro, lyDo });
    // DatSan.LyDoHuy là VARCHAR(255): cắt cho vừa (lý do đầy đủ vẫn nằm ở ThanhToan.LyDoLoi + nhật ký).
    const lyDoHuy = `${vaiTro === 'admin' ? TIEN_TO_LY_DO_HUY_TU_CHOI_ADMIN : TIEN_TO_LY_DO_HUY_TU_CHOI}${lyDo}`.slice(0, 255);
    const nguoiHuy = vaiTro === 'admin' ? 'admin' : 'owner';
    await ketNoi.query(
      `UPDATE DatSan SET TrangThai='cancelled', NguoiHuy=?, LyDoHuy=?, NgayHuy=NOW(), HetHanGiuCho=NULL
       WHERE ${thanhToan.cungDot.sql} AND TrangThai='pending_payment'`,
      [nguoiHuy, lyDoHuy, ...thanhToan.cungDot.thamSo]);
    if (thanhToan.maLichCoDinh) {
      await ketNoi.query("UPDATE LichCoDinh SET TrangThai='cancelled' WHERE MaLichCoDinh=?", [thanhToan.maLichCoDinh]);
    }
    await ghiNhatKyDuyet(ketNoi, vaiTro, maNguoiDung, 'tu_choi_thanh_toan', thanhToan.maThanhToan, lyDo);
    // G11.C2: báo khách đơn đã bị hủy và sân được nhả lại (realtime dat-san/lich do controller phát sau commit).
    await guiThongBao(ketNoi, {
      maNguoiDung: thanhToan.maKhachHang,
      loai: 'payment_failed',
      tieuDe: 'Thanh toán bị từ chối, đơn đã hủy',
      noiDung: `${vaiTro === 'admin' ? 'Quản trị viên' : 'Chủ sân'} đã từ chối xác nhận thanh toán đơn ${thanhToan.maDon}. Lý do: ${lyDo}. `
        + 'Đơn đã bị hủy và sân được nhả lại.',
      loaiThamChieu: 'booking',
      maThamChieu: thanhToan.maDatSan,
    });
    return {
      maDatSan: Number(maDatSan),
      maThanhToan: thanhToan.maThanhToan,
      trangThaiThanhToan: 'failed',
      trangThaiDatSan: 'cancelled',
      lyDo,
    };
  });
}

module.exports = {
  layQr,
  guiAnhChuyenKhoan,
  xacNhanThanhToan,
  tuChoiThanhToan,
};
