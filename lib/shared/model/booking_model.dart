import 'package:badminton_app/core/utils/time_utils.dart';
import 'package:badminton_app/shared/model/court_model.dart';

class Booking {
  final String id;
  final Court court;
  final DateTime date;
  final String timeSlot;
  final int durationMinutes;
  final int totalPrice;

  // Trạng thái lịch đặt sân.
  // Ví dụ: Chờ xác nhận, Đã xác nhận, Đã hoàn thành, Đã hủy.
  final String status;

  // Trạng thái thanh toán riêng biệt với trạng thái đặt sân.
  // Ví dụ: Chờ thanh toán, Chờ xác nhận (đã gửi ảnh), Đã thanh toán, Thanh toán thất bại.
  final String paymentStatus;

  // Chỉ dùng phương thức thanh toán trực tuyến.
  final String paymentMethod;

  // Thông tin giao dịch sau khi backend xác minh (bảng ThanhToan).
  final String? transactionId; // maGiaoDichNganHang (nếu có)
  final DateTime? paidAt; // ngayThanhToan
  final String? transferContent; // noiDungChuyenKhoan (= mã đơn)

  // 'app' = khách đặt qua app (thanh toán QR); 'owner' = chủ sân tạo, trả tại sân.
  final String source;

  // Hoàn tiền (chỉ có khi đơn đã trả tiền rồi bị huỷ): none | waiting_info |
  // processing | refunded | failed.
  final String refundStatus;
  final int refundAmount;

  // Thông tin đơn trên backend (có khi đặt qua API).
  final int? apiId; // maDatSan
  final String? courtName; // tên sân con, vd "Sân 1"
  final String? contactName;
  final String? contactPhone;

  // Trạng thái đánh giá (BE-05a, `GET /khach/dat-san`): backend tính sẵn.
  final bool canReview; // coTheDanhGia: đã chơi xong + thanh toán + chưa đánh giá
  final bool reviewed; // daDanhGia
  final int? reviewStars; // soSaoDanhGia

  // Sửa/xoá đánh giá (BE tính sẵn): buổi đang giữ đánh giá (lịch cố định dùng chung 1 đánh giá) và
  // còn trong 7 ngày + chưa bị ẩn.
  final int? reviewBookingId; // maDatSanDanhGia
  final String? reviewContent; // noiDungDanhGia (mở lại form sửa)
  final bool canEditReview; // coTheSuaDanhGia

  // Trạng thái hiển thị cho khách — BACKEND tính (`trangThaiHienThi`, `nhanTrangThai`,
  // `nhomTrangThai`, `lyDoTuChoi`), app chỉ hiển thị. Xem docs/agent/features/history/api.md.
  final String displayStatus; // awaiting_payment | paid | completed | cancelled_* | expired | ...
  final String statusLabel; // nhãn tiếng Việt hiển thị trên chip
  final String statusGroup; // sap_toi | hoan_thanh | da_huy (tab lọc)
  final String? rejectReason; // lý do chủ sân từ chối ảnh chuyển khoản

  // Khiếu nại chủ sân (backend tính sẵn ở `GET /khach/dat-san`).
  final bool canComplain; // coTheKhieuNai: đơn app đã thanh toán / đã huỷ, chưa khiếu nại
  final bool complained; // daKhieuNai
  final bool slowReview; // chamDuyet: đã gửi ảnh, quá `HanXacNhan` mà chủ sân chưa duyệt (G9.C8)

  // QR check-in (G3, backend tính sẵn ở `GET /khach/dat-san`).
  final bool canCheckIn; // coTheCheckIn: CHỈ đơn đã xác nhận (đơn chờ duyệt không có nút QR, G17), chưa check-in, trong ngày chơi, chưa hết giờ kết thúc
  final bool inCheckInWindow; // trongCuaSoCheckIn: từ `checkin_open_minutes` trước giờ chơi đến hết giờ kết thúc (giờ máy chủ)
  final DateTime? checkedInAt; // thoiDiemCheckIn
  // G17 (YC-7): đơn đã xác nhận qua giờ kết thúc mà khách không check-in → tự hoàn thành + cờ "không đến sân" (không đánh giá được).
  final bool noShow; // khongDenSan
  final String? noShowNote; // ghiChuKhongDenSan: "Khách không đến sân (không check-in)"

  // Hoàn tiền (G4, backend tính sẵn ở `GET /khach/dat-san`; null khi đơn không có khoản hoàn).
  final int? refundId; // maHoanTien (dùng cho đã nhận / chưa nhận)
  final String? refundDetail; // trangThaiHoanTienChiTiet: waiting_info | processing | refunded | received | not_received | escalated
  final String? refundProofUrl; // anhChungTuHoanUrl: ảnh chủ sân chuyển hoàn
  final DateTime? refundDeadline; // hanHoan
  // Khiếu nại hoàn tiền: khoản hoàn đã QUÁ `HanHoan` mà chủ sân chưa hoàn (G9.C8) → nút "Khiếu nại không được hoàn tiền" (gửi chủ sân + admin).
  final bool canComplainRefund; // coTheKhieuNaiHoan
  final bool complainedRefund; // daKhieuNaiHoan
  final DateTime? refundComplainFrom; // choKhieuNaiHoanDen: từ mốc này khách mới được bấm
  final String? movedFromCourt;
  final bool canRejectCourtMove;
  final bool canAcceptCourtMove; // G9.H: nút "Đồng ý chuyển sân"
  final bool acceptedCourtMove; // khách đã đồng ý chuyển sân
  final bool movedCourt;
  final String? refundWindowLabel;
  final String? refundType;
  final int? refundDeadlineMinutes;
  final bool urgentBooking;
  final int? confirmMinutes;
  // G11.J8.1: hạn duyệt theo giờ máy chủ (đơn `awaiting_owner_approval`). `mucHanDuyet`: dai (2 giờ) | vua (30') | gap (15').
  final String? mucHanDuyet;
  final int? hanXacNhanEpochMs; // hạn chủ sân duyệt (mili-giây epoch, cùng nguồn NOW() MySQL)
  final int? gioMayChuEpochMs; // giờ máy chủ lúc trả dữ liệu (mili-giây epoch)

  // G11.F2: ai hủy đơn + lý do + lúc tạo (backend tính ở `GET /khach/dat-san` và `hoa-don-nhap`).
  final String? nguoiHuy; // customer | owner | admin | system (null khi đơn chưa hủy)
  final String? lyDoHuy; // DatSan.LyDoHuy (chủ sân từ chối: "Chu san tu choi thanh toan: <lý do>")
  final DateTime? ngayTao; // thời điểm tạo đơn

  // G11.F6/K9: khách khiếu nại được việc chủ sân từ chối thanh toán (backend tính; chưa có thì luôn false).
  final bool canComplainRejected; // coTheKhieuNaiTuChoi
  final bool complainedRejected; // daKhieuNaiTuChoi: đã khiếu nại việc bị chủ sân từ chối thanh toán (mỗi đơn 1 lần)
  // G11.J9: đơn "Đã tự động hủy" (chủ sân không duyệt kịp).
  final bool canComplainOverdue; // coTheKhieuNaiChamDuyet: đã tự hủy + chưa khiếu nại
  final int? amountToRefund; // soTienPhaiHoan: số tiền chủ sân phải hoàn (null nếu không phải đơn tự hủy)
  final String? paymentRejectReason; // lyDoTuChoiThanhToan
  // G11.J14: lý do chủ sân từ chối hoàn tiền (chỉ có khi khoản hoàn `declined`).
  final String? refundDeclineReason; // lyDoTuChoiHoan

  // G11.G1 (Q5): số liên hệ chủ sân (chính + phụ) để khách gọi xin hủy khi đơn đã gửi ảnh, chờ duyệt.
  final String? ownerPhone; // soDienThoaiChuSan
  final String? ownerPhone2; // soDienThoaiPhuChuSan

  const Booking({
    required this.id,
    required this.court,
    required this.date,
    required this.timeSlot,
    required this.durationMinutes,
    required this.totalPrice,
    this.status = 'Chờ xác nhận',
    this.paymentStatus = 'Chờ thanh toán',
    this.paymentMethod = 'Thanh toán trực tuyến',
    this.transactionId,
    this.paidAt,
    this.transferContent,
    this.source = 'app',
    this.refundStatus = 'none',
    this.refundAmount = 0,
    this.apiId,
    this.courtName,
    this.contactName,
    this.contactPhone,
    this.canReview = false,
    this.reviewed = false,
    this.reviewStars,
    this.reviewBookingId,
    this.reviewContent,
    this.canEditReview = false,
    this.displayStatus = 'awaiting_payment',
    this.statusLabel = 'Đã đặt, chờ thanh toán',
    this.statusGroup = 'sap_toi',
    this.rejectReason,
    this.canComplain = false,
    this.complained = false,
    this.slowReview = false,
    this.canCheckIn = false,
    this.inCheckInWindow = false,
    this.checkedInAt,
    this.noShow = false,
    this.noShowNote,
    this.refundId,
    this.refundDetail,
    this.refundProofUrl,
    this.refundDeadline,
    this.canComplainRefund = false,
    this.complainedRefund = false,
    this.refundComplainFrom,
    this.movedFromCourt,
    this.canRejectCourtMove = false,
    this.canAcceptCourtMove = false,
    this.acceptedCourtMove = false,
    this.movedCourt = false,
    this.refundWindowLabel,
    this.refundType,
    this.refundDeadlineMinutes,
    this.urgentBooking = false,
    this.confirmMinutes,
    this.mucHanDuyet,
    this.hanXacNhanEpochMs,
    this.gioMayChuEpochMs,
    this.nguoiHuy,
    this.lyDoHuy,
    this.ngayTao,
    this.canComplainRejected = false,
    this.complainedRejected = false,
    this.canComplainOverdue = false,
    this.amountToRefund,
    this.refundDeclineReason,
    this.paymentRejectReason,
    this.ownerPhone,
    this.ownerPhone2,
  });

  /// Mã `trangThaiHienThi` dự phòng, CHỈ dùng khi backend cũ chưa trả trường mới (và khi app tự cập nhật
  /// tạm trạng thái trước lần tải lại). Phản chiếu `backend/src/utils/trangThaiDon.js`.
  static String deriveDisplayCode({
    required String apiStatus,
    required String apiPayment,
    String refund = 'none',
    String? rejectReason,
    String? nguoiHuy,
    String? lyDoHuy,
  }) {
    switch (apiStatus) {
      case 'pending_payment':
        if (apiPayment == 'confirming') return 'awaiting_owner_approval';
        if (apiPayment == 'pending' && (rejectReason ?? '').isNotEmpty) {
          return 'payment_rejected';
        }
        return 'awaiting_payment';
      case 'confirmed':
        return 'paid';
      case 'checked_in':
        return 'checked_in';
      case 'completed':
        return 'completed';
      case 'cancelled':
        if (nguoiHuy == 'system' && lyDoHuy == lyDoHuyQuaHanDuyet) return 'auto_cancelled_overdue';
        if (apiPayment == 'failed' && nguoiHuy == 'admin') return 'cancelled_admin_rejected';
        if (apiPayment == 'failed' && nguoiHuy == 'owner') return 'cancelled_owner_rejected';
        if (apiPayment != 'success') return nguoiHuy == 'owner' ? 'cancelled_by_owner' : 'cancelled_unpaid';
        if (refund == 'processing' || refund == 'waiting_info') return 'cancelled_refund_pending';
        if (refund == 'refunded') return 'cancelled_refunded';
        if (refund == 'received') return 'cancelled_refund_received';
        if (refund == 'failed') return 'cancelled_refund_failed';
        return 'cancelled_no_refund';
      case 'expired':
        if (apiPayment == 'late_payment') {
          return refund == 'refunded' ? 'late_payment_refunded' : 'late_payment_refund_pending';
        }
        return 'expired';
      default:
        return 'unknown';
    }
  }

  /// Nhãn + nhóm tab của từng mã (dự phòng; bản chính do backend trả).
  static const Map<String, ({String label, String group})> displayFallback = {
    'awaiting_payment': (label: 'Đã đặt, chờ thanh toán', group: 'sap_toi'),
    'awaiting_owner_approval': (label: awaitingConfirmLabel, group: 'sap_toi'),
    'payment_rejected': (label: 'Bị từ chối, gửi lại ảnh', group: 'sap_toi'),
    'paid': (label: 'Thanh toán thành công (đã duyệt)', group: 'sap_toi'),
    'completed': (label: 'Hoàn thành', group: 'hoan_thanh'),
    'cancelled_refund_pending': (label: 'Đã hủy, chờ hoàn tiền', group: 'da_huy'),
    'cancelled_refunded': (label: 'Đã hủy, đã hoàn tiền', group: 'da_huy'),
    'cancelled_refund_received': (label: 'Đã hủy, đã nhận lại tiền', group: 'da_huy'),
    'cancelled_refund_failed': (label: 'Đã hủy, hoàn tiền thất bại', group: 'da_huy'),
    'cancelled_no_refund': (label: 'Đã hủy, không hoàn tiền', group: 'da_huy'),
    'cancelled_unpaid': (label: 'Đã hủy (chưa thanh toán)', group: 'da_huy'),
    'expired': (label: 'Đã hủy do quá giờ thanh toán', group: 'da_huy'),
    'auto_cancelled_overdue': (label: 'Đã tự động hủy', group: 'da_huy'),
    'auto_cancelled_refund_declined': (label: 'Đã tự động hủy, chủ sân từ chối hoàn tiền', group: 'da_huy'),
    'cancelled_owner_rejected': (label: 'Đã hủy, chủ sân từ chối thanh toán', group: 'da_huy'),
    'cancelled_by_owner': (label: 'Đã hủy bởi chủ sân', group: 'da_huy'),
    'cancelled_admin_rejected': (label: 'Đã hủy, quản trị viên từ chối thanh toán', group: 'da_huy'),
    'late_payment_refund_pending': (label: 'Quá hạn, chờ admin hoàn tiền', group: 'da_huy'),
    'late_payment_refunded': (label: 'Quá hạn, đã hoàn tiền', group: 'da_huy'),
    'checked_in': (label: 'Đã check-in', group: 'sap_toi'),
    'no_show': (label: 'Không đến sân', group: 'da_huy'),
    'unknown': (label: 'Không xác định', group: 'sap_toi'),
  };

  /// Nhãn chip của đơn đã gửi ảnh chuyển khoản, đang chờ chủ sân duyệt (G9.M1): sân ĐÃ được giữ,
  /// chỉ chưa được xác nhận. Backend vẫn trả "Chờ chủ sân duyệt" nên app đổi nhãn qua [labelFor].
  static const String awaitingConfirmLabel = 'Đã giữ chỗ - chờ xác nhận';

  /// `DatSan.LyDoHuy` do job tự hủy quá hạn duyệt ghi (khớp backend `LY_DO_HUY_QUA_HAN_DUYET`).
  static const String lyDoHuyQuaHanDuyet = 'Qua han duyet';

  /// Tiền tố lý do chủ sân/Admin ghi vào `LyDoHuy` khi từ chối thanh toán (không dấu, do backend ghi).
  static final RegExp _tienToTuChoi = RegExp(r'^(Chu san|Quan tri vien) tu choi thanh toan:\s*', caseSensitive: false);

  /// Lý do người từ chối nhập (bỏ tiền tố của backend); null nếu không phải lý do từ chối thanh toán.
  static String? rejectReasonFromCancel(String? lyDoHuy) {
    final text = lyDoHuy?.trim() ?? '';
    if (text.isEmpty || !_tienToTuChoi.hasMatch(text)) return null;
    final reason = text.replaceFirst(_tienToTuChoi, '').trim();
    return reason.isEmpty ? null : reason;
  }

  /// Câu banner đáy màn hình cho đơn đã hủy (G11.F3/F5/F6/G3); null nếu chưa hủy / không có banner riêng.
  /// Khách hủy → "Bạn đã hủy lịch đặt"; chủ sân → "Chủ sân đã hủy lịch đặt"; Admin → "Quản trị viên đã hủy lịch đặt";
  /// hệ thống → quá giờ thanh toán / quá hạn duyệt (Q7).
  static String? cancelBannerMessage({required String displayStatus, String? nguoiHuy}) {
    if (displayStatus == 'expired') return 'Đã hủy do quá giờ thanh toán';
    if (displayStatus == 'auto_cancelled_overdue' || displayStatus == 'auto_cancelled_refund_declined') {
      return 'Đã hủy do quá hạn duyệt';
    }
    switch (nguoiHuy) {
      case 'customer':
        return 'Bạn đã hủy lịch đặt';
      case 'owner':
        return 'Chủ sân đã hủy lịch đặt';
      case 'admin':
        return 'Quản trị viên đã hủy lịch đặt';
    }
    return null;
  }

  /// Đặt gấp (G9.C3): lúc gửi ảnh còn dưới [urgentThresholdMinutes] phút đến giờ chơi thì chủ sân chỉ có
  /// [urgentConfirmMinutes] phút để xác nhận (đơn thường 30 phút). Số này khớp cấu hình BE
  /// `urgent_threshold_minutes` / `confirm_urgent_minutes`; app chỉ dùng để nhắc, backend vẫn là nơi quyết định.
  /// Thời hạn chủ sân phải hoàn tiền (G9.C2, đổi ở G17 YC-1), chỉ để HIỂN THỊ (hằng dự phòng khi BE chưa trả `hanHoanChu`):
  /// khách tự huỷ = 48 giờ; hệ thống tự hủy do chủ sân không duyệt kịp = 24 giờ; chủ sân huỷ / khoá sân /
  /// đổi sân khách từ chối = 30 phút. Hạn thật là `hanHoan` do backend trả (ưu tiên `hanHoanChu`);
  /// nút khiếu nại hiện theo `coTheKhieuNaiHoan`.
  static const String refundWindowCustomerCancel = '48 giờ';
  static const String refundWindowAutoCancel = '24 giờ';
  static const String refundWindowOwnerCancel = '30 phút';

  /// Nhãn hiển thị cuối cùng cho một mã trạng thái: chỉ thay nhãn của `awaiting_owner_approval`.
  static String labelFor(String displayCode, String backendLabel) =>
      displayCode == 'awaiting_owner_approval' ? awaitingConfirmLabel : backendLabel;

  /// Suy mã trạng thái từ các nhãn tiếng Việt cũ (`status`, `paymentStatus`) khi app cập nhật tạm.
  static String _codeFromLabels(
    String status,
    String paymentStatus,
    String refund,
    String? rejectReason, [
    String? nguoiHuy,
    String? lyDoHuy,
  ]) {
    final apiStatus = switch (status) {
      'Đã hủy' => 'cancelled',
      'Đã hoàn thành' => 'completed',
      'Đã xác nhận' => 'confirmed',
      _ => 'pending_payment',
    };
    final apiPayment = switch (paymentStatus) {
      'Đã thanh toán' => 'success',
      'Chờ xác nhận' => 'confirming',
      'Chờ thanh toán' => 'pending',
      'Thanh toán thất bại' => 'failed',
      _ => '',
    };
    return deriveDisplayCode(
      apiStatus: apiStatus,
      apiPayment: apiPayment,
      refund: refund,
      rejectReason: rejectReason,
      nguoiHuy: nguoiHuy,
      lyDoHuy: lyDoHuy,
    );
  }

  /// Giờ kết thúc ("HH:mm") = giờ bắt đầu + thời lượng.
  String get endTimeSlot => toApiTime(parseHm(timeSlot) + durationMinutes);

  /// Thời điểm bắt đầu chơi (giờ Việt Nam, không múi giờ) = ngày + giờ bắt đầu của đơn.
  DateTime get startAt => DateTime(date.year, date.month, date.day).add(Duration(minutes: parseHm(timeSlot)));

  /// Đặt gấp tại thời điểm [at]: chưa tới giờ chơi và còn dưới [urgentThresholdMinutes] phút.
  bool isUrgentAt(DateTime _) => urgentBooking;

  String get refundWindowText {
    if (refundDeadlineMinutes == null) return 'Admin sẽ xử lý khoản hoàn này.';
    if (refundWindowLabel != null && refundWindowLabel!.isNotEmpty) return refundWindowLabel!;
    return switch (refundType) {
      'cancel' || 'overpay' => refundWindowCustomerCancel,
      // Đơn tự hủy quá hạn duyệt cũng là owner_cancel nhưng hạn 24 giờ (≥ 1440'); chủ sân hủy vẫn 30'.
      'owner_cancel' when (refundDeadlineMinutes ?? 0) >= 1440 => refundWindowAutoCancel,
      'owner_cancel' || 'closure' || 'incident' => refundWindowOwnerCancel,
      _ => 'theo hạn hiển thị',
    };
  }

  bool get isPaid => paymentStatus == 'Đã thanh toán';

  /// Theo nhóm tab do backend trả (`da_huy` gồm cả đơn hết hạn giữ chỗ).
  bool get isCancelled => statusGroup == 'da_huy';

  bool get isCompleted => statusGroup == 'hoan_thanh';

  /// Đơn app còn thanh toán/xem thanh toán được: chờ thanh toán, chờ chủ sân duyệt (xem trạng thái),
  /// hoặc bị từ chối ảnh (gửi lại ảnh). Đơn xong/huỷ/chủ sân tạo không có hoá đơn để tải.
  bool get canPay =>
      source == 'app' &&
      (displayStatus == 'awaiting_payment' ||
          displayStatus == 'awaiting_owner_approval' ||
          displayStatus == 'payment_rejected');

  bool get isPaymentRejected => displayStatus == 'payment_rejected';

  bool get isCheckedIn => displayStatus == 'checked_in' || checkedInAt != null;

  /// Còn huỷ được: chưa huỷ, chưa hoàn thành và chưa check-in (đã đến sân thì không huỷ).
  bool get canCancel => !isCancelled && !isCompleted && !isCheckedIn;

  bool get hasRefund => refundStatus != 'none' && refundAmount > 0;

  /// Khối "Hoàn tiền" trong thẻ đơn (đơn đã huỷ có hoàn tiền).
  bool get showRefundBlock =>
      displayStatus == 'cancelled_refund_pending' ||
      displayStatus == 'cancelled_refunded' ||
      displayStatus == 'cancelled_refund_received' ||
      displayStatus == 'cancelled_refund_failed' ||
      isRefundDeclined ||
      (isAutoCancelled && (amountToRefund ?? refundAmount) > 0) ||
      (refundId != null && refundDetail == 'refunded');

  /// G11.J9: đơn tự động hủy do chủ sân không duyệt kịp hạn.
  bool get isAutoCancelled => displayStatus == 'auto_cancelled_overdue' || displayStatus == 'auto_cancelled_refund_declined';

  /// G11.K10: chủ sân BẮT BUỘC hoàn 100% (đơn tự hủy quá hạn duyệt, hoặc đơn bị chủ sân từ chối thanh toán mà Admin đã chấp
  /// nhận khiếu nại → `cancelled_refund_pending`, `nguoiHuy='owner'`, loại hoàn `owner_cancel`).
  bool get ownerMustRefund =>
      (isAutoCancelled && !isRefundDeclined) ||
      (displayStatus == 'cancelled_refund_pending' && nguoiHuy == 'owner' && refundType == 'owner_cancel');

  /// G11.J14: đơn tự hủy mà chủ sân đã từ chối hoàn tiền (backend trả `auto_cancelled_refund_declined`): hiện lý do + nút
  /// khiếu nại ngay. Không dùng riêng `refundDetail=='declined'` vì khoản hoàn bị thu hồi (G11.K4) cũng là `declined`.
  bool get isRefundDeclined => displayStatus == 'auto_cancelled_refund_declined';

  /// Form khiếu nại duy nhất: còn khiếu nại được (khiếu nại chung chưa gửi, hoặc khoản hoàn còn khiếu nại được).
  /// Lý do cụ thể do khách chọn trong form; backend kiểm tra lại và phân loại.
  bool get canFileComplaint => apiId != null && (canComplain || canComplainRefund);

  /// Đơn đã có khiếu nại (chung hoặc hoàn tiền) và không còn khiếu nại thêm được → nút hiện "Đã khiếu nại".
  bool get isComplaintSent => !canFileComplaint && (complained || complainedRefund);

  /// Còn nhập/sửa được tài khoản nhận hoàn: khoản hoàn chưa được chủ sân chuyển (backend chỉ nhận ở nhóm này).
  bool get canEnterRefundAccount =>
      apiId != null &&
      refundId != null &&
      const {'waiting_info', 'processing', 'not_received', 'escalated'}.contains(refundDetail);

  /// Huỷ dưới 12 giờ: không được hoàn tiền.
  bool get isNoRefund => displayStatus == 'cancelled_no_refund';

  Booking copyWith({
    String? id,
    Court? court,
    DateTime? date,
    String? timeSlot,
    int? durationMinutes,
    int? totalPrice,
    String? status,
    String? paymentStatus,
    String? paymentMethod,
    String? transactionId,
    DateTime? paidAt,
    String? transferContent,
    String? source,
    String? refundStatus,
    int? refundAmount,
    int? apiId,
    String? courtName,
    String? contactName,
    String? contactPhone,
    bool? canReview,
    bool? reviewed,
    int? reviewStars,
    int? reviewBookingId,
    String? reviewContent,
    bool? canEditReview,
    String? displayStatus,
    String? statusLabel,
    String? statusGroup,
    String? rejectReason,
    bool? canComplain,
    bool? complained,
    bool? slowReview,
    bool? canCheckIn,
    bool? inCheckInWindow,
    DateTime? checkedInAt,
    bool? noShow,
    String? noShowNote,
    int? refundId,
    String? refundDetail,
    String? refundProofUrl,
    DateTime? refundDeadline,
    bool? canComplainRefund,
    bool? complainedRefund,
    DateTime? refundComplainFrom,
    String? nguoiHuy,
    String? lyDoHuy,
    DateTime? ngayTao,
    bool? canComplainRejected,
    bool? complainedRejected,
    String? paymentRejectReason,
    String? ownerPhone,
    String? ownerPhone2,
  }) {
    // App cập nhật tạm `status`/`paymentStatus` (vd vừa thanh toán/huỷ) mà không kèm trạng thái hiển thị
    // → suy lại ở đây; lần tải lại kế tiếp sẽ lấy bản chính từ backend.
    final changedLegacy = (status != null || paymentStatus != null || refundStatus != null) &&
        displayStatus == null;
    var nextCode = displayStatus ?? this.displayStatus;
    var nextLabel = statusLabel ?? this.statusLabel;
    var nextGroup = statusGroup ?? this.statusGroup;
    if (changedLegacy) {
      nextCode = _codeFromLabels(
        status ?? this.status,
        paymentStatus ?? this.paymentStatus,
        refundStatus ?? this.refundStatus,
        rejectReason ?? this.rejectReason,
        nguoiHuy ?? this.nguoiHuy,
        lyDoHuy ?? this.lyDoHuy,
      );
      nextLabel = displayFallback[nextCode]!.label;
      nextGroup = displayFallback[nextCode]!.group;
    }
    return Booking(
      id: id ?? this.id,
      court: court ?? this.court,
      date: date ?? this.date,
      timeSlot: timeSlot ?? this.timeSlot,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      totalPrice: totalPrice ?? this.totalPrice,
      status: status ?? this.status,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      transactionId: transactionId ?? this.transactionId,
      paidAt: paidAt ?? this.paidAt,
      transferContent: transferContent ?? this.transferContent,
      source: source ?? this.source,
      refundStatus: refundStatus ?? this.refundStatus,
      refundAmount: refundAmount ?? this.refundAmount,
      apiId: apiId ?? this.apiId,
      courtName: courtName ?? this.courtName,
      contactName: contactName ?? this.contactName,
      contactPhone: contactPhone ?? this.contactPhone,
      canReview: canReview ?? this.canReview,
      reviewed: reviewed ?? this.reviewed,
      reviewStars: reviewStars ?? this.reviewStars,
      reviewBookingId: reviewBookingId ?? this.reviewBookingId,
      reviewContent: reviewContent ?? this.reviewContent,
      canEditReview: canEditReview ?? this.canEditReview,
      displayStatus: nextCode,
      statusLabel: nextLabel,
      statusGroup: nextGroup,
      rejectReason: rejectReason ?? this.rejectReason,
      canComplain: canComplain ?? this.canComplain,
      complained: complained ?? this.complained,
      slowReview: slowReview ?? this.slowReview,
      canCheckIn: canCheckIn ?? this.canCheckIn,
      inCheckInWindow: inCheckInWindow ?? this.inCheckInWindow,
      checkedInAt: checkedInAt ?? this.checkedInAt,
      noShow: noShow ?? this.noShow,
      noShowNote: noShowNote ?? this.noShowNote,
      refundId: refundId ?? this.refundId,
      refundDetail: refundDetail ?? this.refundDetail,
      refundProofUrl: refundProofUrl ?? this.refundProofUrl,
      refundDeadline: refundDeadline ?? this.refundDeadline,
      canComplainRefund: canComplainRefund ?? this.canComplainRefund,
      complainedRefund: complainedRefund ?? this.complainedRefund,
      refundComplainFrom: refundComplainFrom ?? this.refundComplainFrom,
      nguoiHuy: nguoiHuy ?? this.nguoiHuy,
      lyDoHuy: lyDoHuy ?? this.lyDoHuy,
      ngayTao: ngayTao ?? this.ngayTao,
      canComplainRejected: canComplainRejected ?? this.canComplainRejected,
      complainedRejected: complainedRejected ?? this.complainedRejected,
      paymentRejectReason: paymentRejectReason ?? this.paymentRejectReason,
      ownerPhone: ownerPhone ?? this.ownerPhone,
      ownerPhone2: ownerPhone2 ?? this.ownerPhone2,
      canComplainOverdue: canComplainOverdue,
      amountToRefund: amountToRefund,
      refundDeclineReason: refundDeclineReason,
      mucHanDuyet: mucHanDuyet,
      hanXacNhanEpochMs: hanXacNhanEpochMs,
      gioMayChuEpochMs: gioMayChuEpochMs,
    );
  }
}

