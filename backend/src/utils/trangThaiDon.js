// Trạng thái ĐƠN hiển thị cho khách: backend tính từ 3 cột (DatSan.TrangThai, ThanhToan.TrangThai,
// ThanhToan.TrangThaiHoanTien), app chỉ hiển thị nhãn + gom tab. Hàm thuần, không đụng DB.
// Nhóm tab: sap_toi (Sắp tới) · hoan_thanh (Đã hoàn thành) · da_huy (Đã hủy).

const NHOM = { SAP_TOI: 'sap_toi', HOAN_THANH: 'hoan_thanh', DA_HUY: 'da_huy' };

const BANG_TRANG_THAI = {
  awaiting_payment: { nhan: 'Đã đặt, chờ thanh toán', nhom: NHOM.SAP_TOI },
  awaiting_owner_approval: { nhan: 'Chờ chủ sân duyệt', nhom: NHOM.SAP_TOI },
  payment_rejected: { nhan: 'Bị từ chối, gửi lại ảnh', nhom: NHOM.SAP_TOI },
  paid: { nhan: 'Thanh toán thành công (đã duyệt)', nhom: NHOM.SAP_TOI },
  completed: { nhan: 'Hoàn thành', nhom: NHOM.HOAN_THANH },
  cancelled_refund_pending: { nhan: 'Đã hủy, chờ hoàn tiền', nhom: NHOM.DA_HUY },
  cancelled_refunded: { nhan: 'Đã hủy, đã hoàn tiền', nhom: NHOM.DA_HUY },
  cancelled_refund_failed: { nhan: 'Đã hủy, hoàn tiền thất bại', nhom: NHOM.DA_HUY },
  cancelled_no_refund: { nhan: 'Đã hủy, không hoàn tiền', nhom: NHOM.DA_HUY },
  cancelled_unpaid: { nhan: 'Đã hủy (chưa thanh toán)', nhom: NHOM.DA_HUY },
  expired: { nhan: 'Đã hủy do quá giờ thanh toán', nhom: NHOM.DA_HUY }, // G11.A2 (trước: 'Hết hạn giữ chỗ')
  late_payment_refund_pending: { nhan: 'Quá hạn, chờ admin hoàn tiền', nhom: NHOM.DA_HUY },
  late_payment_refunded: { nhan: 'Quá hạn, đã hoàn tiền', nhom: NHOM.DA_HUY },
  // G11.J: chủ sân không duyệt kịp hạn → hệ thống tự hủy (DatSan cancelled, NguoiHuy=system, LyDoHuy='Qua han duyet').
  auto_cancelled_overdue: { nhan: 'Đã tự động hủy', nhom: NHOM.DA_HUY },
  // G11.J13: đơn tự hủy mà chủ sân TỪ CHỐI hoàn tiền (HoanTien.TrangThai='declined') → khách khiếu nại được ngay.
  auto_cancelled_refund_declined: { nhan: 'Đã tự động hủy, chủ sân từ chối hoàn tiền', nhom: NHOM.DA_HUY },
  // Trạng thái mới (Task 0.6; mục C của TAI_LIEU_THUC_HIEN.md). Slot của các đơn này VẪN được giữ (SLOT_BAN).
  awaiting_admin_overdue: { nhan: 'Quá hạn xác nhận, chờ Admin', nhom: NHOM.SAP_TOI },
  awaiting_reconcile: { nhan: 'Chờ đối soát giao dịch', nhom: NHOM.SAP_TOI },
  awaiting_topup: { nhan: 'Chuyển thiếu, cần bổ sung tiền', nhom: NHOM.SAP_TOI },
  paid_overpay_refund_pending: { nhan: 'Đã xác nhận, chờ hoàn tiền chuyển dư', nhom: NHOM.SAP_TOI },
  checked_in: { nhan: 'Đã check-in', nhom: NHOM.SAP_TOI },
  no_show: { nhan: 'Không đến sân', nhom: NHOM.DA_HUY },
  cancelled_refund_received: { nhan: 'Đã hủy, đã nhận lại tiền', nhom: NHOM.DA_HUY },
  // G11.A2: chủ sân từ chối thanh toán = hủy luôn (ThanhToan 'failed', NguoiHuy 'owner'); chủ sân hủy đơn chưa thu tiền qua hệ thống.
  cancelled_owner_rejected: { nhan: 'Đã hủy, chủ sân từ chối thanh toán', nhom: NHOM.DA_HUY },
  cancelled_by_owner: { nhan: 'Đã hủy bởi chủ sân', nhom: NHOM.DA_HUY },
  // G11.A4: Admin từ chối thanh toán thay chủ sân (DatSan.NguoiHuy='admin'). Không khiếu nại được (xem NGHIEP_VU_G11 §17).
  cancelled_admin_rejected: { nhan: 'Đã hủy, quản trị viên từ chối thanh toán', nhom: NHOM.DA_HUY },
};

// Dữ liệu thiếu/lạ (vd null, giá trị enum mới chưa biết) → nhãn mặc định, không ném lỗi.
const MAC_DINH = { ma: 'unknown', nhan: 'Không xác định', nhom: NHOM.SAP_TOI };

// G11.J: giá trị DatSan.LyDoHuy do job tự hủy quá hạn duyệt ghi (dùng chung với jobs/hetHanGiuCho.js).
const LY_DO_HUY_QUA_HAN_DUYET = 'Qua han duyet';

// `hoanTienDaTuChoi` = khoản hoàn mới nhất của đơn đang `declined` (G11.J12/K4); cột cũ ThanhToan.TrangThaiHoanTien khi đó vẫn là 'processing'.
function xacDinhMa({ trangThai, trangThaiThanhToan, trangThaiHoanTien, loaiHoanTien, lyDoTuChoi, nguoiHuy, lyDoHuy, hoanTienDaTuChoi }) {
  switch (trangThai) {
    case 'pending_payment':
      if (trangThaiThanhToan === 'confirming') return 'awaiting_owner_approval';
      if (trangThaiThanhToan === 'overdue') return 'awaiting_admin_overdue';
      if (trangThaiThanhToan === 'reconciling') return 'awaiting_reconcile';
      if (trangThaiThanhToan === 'underpaid') return 'awaiting_topup';
      if (trangThaiThanhToan === 'pending' && lyDoTuChoi) return 'payment_rejected';
      return 'awaiting_payment';
    case 'confirmed':
      // Đã trả đủ nhưng còn khoản chuyển dư chờ hoàn (HoanTien.Loai='overpay') → hiện riêng, đơn vẫn hiệu lực.
      if (loaiHoanTien === 'overpay' && (trangThaiHoanTien === 'waiting_info' || trangThaiHoanTien === 'processing')) {
        return 'paid_overpay_refund_pending';
      }
      return 'paid';
    case 'checked_in':
      return 'checked_in';
    case 'no_show':
      return 'no_show';
    case 'completed':
      return 'completed';
    case 'cancelled': {
      if (nguoiHuy === 'system' && lyDoHuy === LY_DO_HUY_QUA_HAN_DUYET) {
        return hoanTienDaTuChoi ? 'auto_cancelled_refund_declined' : 'auto_cancelled_overdue';
      }
      // G11.A2: phân biệt ai hủy khi chưa có tiền được duyệt (đơn đã duyệt giữ nhãn theo trạng thái hoàn tiền bên dưới).
      if (trangThaiThanhToan === 'failed' && nguoiHuy === 'admin') return 'cancelled_admin_rejected';
      if (trangThaiThanhToan === 'failed' && nguoiHuy === 'owner') {
        // G11.K5: chủ sân từ chối thanh toán nhưng Admin chấp nhận khiếu nại → có khoản hoàn (theo trạng thái hoàn như đơn đã duyệt).
        // Khoản hoàn đã bị chốt không hoàn (declined, thu hồi gậy) hoặc chưa có khoản hoàn → giữ nhãn "chủ sân từ chối thanh toán".
        if (!hoanTienDaTuChoi) {
          if (trangThaiHoanTien === 'processing' || trangThaiHoanTien === 'waiting_info') return 'cancelled_refund_pending';
          if (trangThaiHoanTien === 'refunded') return 'cancelled_refunded';
          if (trangThaiHoanTien === 'received') return 'cancelled_refund_received';
        }
        return 'cancelled_owner_rejected';
      }
      if (trangThaiThanhToan !== 'success') return nguoiHuy === 'owner' ? 'cancelled_by_owner' : 'cancelled_unpaid';
      if (trangThaiHoanTien === 'processing' || trangThaiHoanTien === 'waiting_info') {
        return 'cancelled_refund_pending';
      }
      if (trangThaiHoanTien === 'refunded') return 'cancelled_refunded';
      if (trangThaiHoanTien === 'received') return 'cancelled_refund_received';
      if (trangThaiHoanTien === 'failed') return 'cancelled_refund_failed';
      return 'cancelled_no_refund'; // none (hủy dưới 12 giờ, số tiền hoàn 0) hoặc thiếu dữ liệu
    }
    case 'expired':
      if (trangThaiThanhToan === 'late_payment') {
        return ['refunded', 'received'].includes(trangThaiHoanTien) ? 'late_payment_refunded' : 'late_payment_refund_pending';
      }
      return 'expired';
    default:
      return null;
  }
}

// → { ma, nhan, nhom }
function tinhTrangThaiHienThi(thongTin) {
  const ma = xacDinhMa(thongTin || {});
  if (!ma) return { ...MAC_DINH };
  return { ma, ...BANG_TRANG_THAI[ma] };
}

// Gắn 3 trường vào 1 dòng đơn: trangThaiHienThi, nhanTrangThai, nhomTrangThai.
function ganTrangThaiHienThi(don) {
  const { ma, nhan, nhom } = tinhTrangThaiHienThi({
    trangThai: don.trangThai ?? don.trangThaiDatSan,
    trangThaiThanhToan: don.trangThaiThanhToan,
    trangThaiHoanTien: don.trangThaiHoanTien,
    loaiHoanTien: don.loaiHoanTien,
    soTienHoan: don.soTienHoan,
    lyDoTuChoi: don.lyDoTuChoi,
    nguoiHuy: don.nguoiHuy,
    lyDoHuy: don.lyDoHuy,
    hoanTienDaTuChoi: don.hoanTienDaTuChoi ?? don.trangThaiHoanTienChiTiet === 'declined',
  });
  return { ...don, trangThaiHienThi: ma, nhanTrangThai: nhan, nhomTrangThai: nhom };
}

// G17.E: trạng thái ThanhToan tính là "đã thanh toán" để khách được khiếu nại (đã gửi ảnh chuyển khoản / được duyệt / bị chủ sân từ chối ...).
// 'pending' (mới giữ chỗ, chưa trả) và 'expired' (không trả kịp) KHÔNG có trong danh sách → đơn đó không có nút Khiếu nại.
// Đơn bị hệ thống tự hủy do quá hạn duyệt (auto_cancelled_*) luôn được khiếu nại, xét riêng ở nơi dùng.
const DA_THANH_TOAN = ['confirming', 'success', 'failed', 'overdue', 'underpaid', 'reconciling', 'late_payment'];

module.exports = { tinhTrangThaiHienThi, ganTrangThaiHienThi, BANG_TRANG_THAI, NHOM, LY_DO_HUY_QUA_HAN_DUYET, DA_THANH_TOAN };
