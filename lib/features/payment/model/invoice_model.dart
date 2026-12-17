import 'package:badminton_app/core/network/api_client.dart';

/// Một ảnh chuyển khoản khách đã gửi cho đơn (mới nhất trước trong danh sách).
class PaymentProof {
  final int id; // maChungTu
  final String imageUrl; // anhUrl (đường dẫn tương đối)
  final String sentAt; // ngayGui (chuỗi từ backend)
  final String? transferredAt; // thoiDiemChuyen (khách tự nhập, có thể null)
  final String result; // pending | accepted | rejected
  final String? reason; // lyDo (khi bị từ chối)

  const PaymentProof({
    required this.id,
    required this.imageUrl,
    required this.sentAt,
    required this.result,
    this.transferredAt,
    this.reason,
  });

  factory PaymentProof.fromJson(Map<String, dynamic> json) {
    String? text(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return PaymentProof(
      id: Invoice._toInt(json['maChungTu']),
      imageUrl: (json['anhUrl'] ?? '').toString(),
      sentAt: (json['ngayGui'] ?? '').toString(),
      transferredAt: text(json['thoiDiemChuyen']),
      result: (json['ketQua'] ?? 'pending').toString(),
      reason: text(json['lyDo']),
    );
  }

  /// Đường dẫn ảnh đầy đủ (ghép địa chỉ máy chủ) để hiển thị.
  String get resolvedImageUrl => ApiClient.resolveFileUrl(imageUrl);

  bool get isRejected => result == 'rejected';
  bool get isAccepted => result == 'accepted';
}

/// Hóa đơn thanh toán của một đơn đặt sân.
class Invoice {
  final int bookingId;
  final String orderCode;
  final int amount;
  final String bookingStatus; // pending_payment | confirmed | expired | cancelled...
  final String paymentStatus; // pending | confirming (đợi chủ sân xác nhận) | success | expired | late_payment
  /// Giây còn giữ chỗ. null khi khách đã gửi ảnh (đang chờ chủ sân xác nhận, không còn đếm ngược giữ chỗ).
  final int? remainingSeconds;
  /// Hạn chủ sân xác nhận (chuỗi từ backend) và số giây còn lại; có thể null, có thể âm (quá hạn).
  final String? confirmDeadline;
  final int? confirmRemainingSeconds;
  /// Các ảnh đã gửi (mới nhất trước) và số ảnh tối đa cho phép (mặc định 5).
  final List<PaymentProof> proofs;
  final int maxProofs;
  final String? qrUrl;
  /// Nội dung mã VietQR do backend dựng sẵn; app tự vẽ thành QR (không cần mạng ngoài).
  final String? qrPayload;
  /// Backend chưa cấu hình tài khoản nhận tiền (BANK_*) nên chưa có QR.
  final bool paymentNotConfigured;
  final String transferContent;

  // Tài khoản nhận tiền hiển thị cạnh QR (chỉ có khi pending/confirming).
  final String? bankCode;
  final String? bankName;
  final String? accountNumber;
  final String? accountName;

  // Ảnh chuyển khoản khách đã gửi (đường dẫn tương đối) và lý do chủ sân từ chối lần trước.
  final String? proofImageUrl;
  final String? rejectReason;

  /// Đã gửi ảnh mà chủ sân chưa duyệt quá hạn (mặc định 30 phút).
  final bool slowReview;
  final bool urgentBooking;
  final int? confirmMinutes;
  // G11.J8.1: hạn duyệt theo giờ máy chủ. `mucHanDuyet`: dai (2 giờ) | vua (30') | gap (15').
  final String? mucHanDuyet;
  final int? hanXacNhanEpochMs; // mili-giây epoch (cùng nguồn NOW() MySQL)
  final int? gioMayChuEpochMs; // giờ máy chủ lúc trả hóa đơn

  // G11.F2/F6: trạng thái hiển thị + ai hủy/lý do hủy (backend tính ở `hoa-don-nhap`).
  final String? displayStatus; // trangThaiHienThi
  final String? statusLabel; // nhanTrangThai
  final String? nguoiHuy; // customer | owner | admin | system
  final String? lyDoHuy;
  // G11.J9/K9: khiếu nại sau khi đơn bị hủy (backend tính; chưa có thì false).
  final bool canComplain; // coTheKhieuNai: còn khiếu nại được (form khiếu nại duy nhất)
  final bool canComplainOverdue; // coTheKhieuNaiChamDuyet: đơn đã "Đã tự động hủy"
  final bool canComplainRejected; // coTheKhieuNaiTuChoi: chủ sân từ chối thanh toán
  final bool complainedRejected; // daKhieuNaiTuChoi
  final String? paymentRejectReason; // lyDoTuChoiThanhToan: lý do chủ sân từ chối (ThanhToan.LyDoLoi)
  // G11.J9: đơn tự hủy → chủ sân phải hoàn 100% = `soTienPhaiHoan` trước `hanHoan` (hạn dạng chữ: `hanHoanChu`, vd "24 giờ" cho đơn tự hủy).
  final int? amountToRefund;
  final String? refundDeadline;
  // G11.J14: chủ sân từ chối hoàn tiền → lý do + khiếu nại hoàn mở ngay (backend tính ở `hoa-don-nhap`).
  final int? refundId; // maHoanTien (khoản hoàn mới nhất của đơn)
  final String? refundDeclineReason; // lyDoTuChoiHoan
  final bool canComplainRefund; // coTheKhieuNaiHoan
  final String? refundWindowLabel;
  // G11.B3/F7: số liên hệ chủ sân để khách nhờ hủy khi đã gửi ảnh.
  final String? ownerPhone; // soDienThoaiChuSan
  final String? ownerPhone2; // soDienThoaiPhuChuSan

  const Invoice({
    required this.bookingId,
    required this.orderCode,
    required this.amount,
    required this.bookingStatus,
    required this.paymentStatus,
    required this.remainingSeconds,
    this.confirmDeadline,
    this.confirmRemainingSeconds,
    this.proofs = const [],
    this.maxProofs = 5,
    required this.qrUrl,
    this.qrPayload,
    this.paymentNotConfigured = false,
    required this.transferContent,
    this.bankCode,
    this.bankName,
    this.accountNumber,
    this.accountName,
    this.proofImageUrl,
    this.rejectReason,
    this.slowReview = false,
    this.urgentBooking = false,
    this.confirmMinutes,
    this.mucHanDuyet,
    this.hanXacNhanEpochMs,
    this.gioMayChuEpochMs,
    this.displayStatus,
    this.statusLabel,
    this.nguoiHuy,
    this.lyDoHuy,
    this.canComplain = false,
    this.canComplainOverdue = false,
    this.canComplainRejected = false,
    this.complainedRejected = false,
    this.paymentRejectReason,
    this.amountToRefund,
    this.refundDeadline,
    this.refundId,
    this.refundDeclineReason,
    this.canComplainRefund = false,
    this.refundWindowLabel,
    this.ownerPhone,
    this.ownerPhone2,
  });

  /// DECIMAL của MySQL có thể về dạng chuỗi ("120000"), nên nhận cả số lẫn chuỗi.
  static int _toInt(dynamic v) =>
      v is num ? v.toInt() : int.parse(v.toString().split('.').first);

  static String? _nonEmpty(dynamic v) {
    final text = v?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  factory Invoice.fromJson(Map<String, dynamic> json) {
    final account = json['taiKhoanNhan'] is Map
        ? (json['taiKhoanNhan'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    return Invoice(
      bookingId: _toInt(json['maDatSan']),
      orderCode: json['maDon'] as String,
      amount: _toInt(json['soTien']),
      bookingStatus: json['trangThaiDatSan'] as String,
      paymentStatus: json['trangThaiThanhToan'] as String,
      remainingSeconds:
          json['conLaiGiay'] == null ? null : _toInt(json['conLaiGiay']),
      confirmDeadline: _nonEmpty(json['hanXacNhan']),
      confirmRemainingSeconds: json['conLaiXacNhanGiay'] == null
          ? null
          : _toInt(json['conLaiXacNhanGiay']),
      proofs: json['chungTu'] is List
          ? (json['chungTu'] as List)
              .whereType<Map>()
              .map((e) => PaymentProof.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const <PaymentProof>[],
      maxProofs: json['soAnhToiDa'] == null ? 5 : _toInt(json['soAnhToiDa']),
      qrUrl: json['anhQrUrl'] as String?,
      qrPayload: _nonEmpty(json['maQr']),
      paymentNotConfigured: json['chuaCauHinhThanhToan'] == true,
      transferContent:
          (json['noiDungChuyenKhoan'] as String?) ?? (json['maDon'] as String),
      bankCode: _nonEmpty(account['maNganHang']),
      bankName: _nonEmpty(account['tenNganHang']),
      accountNumber: _nonEmpty(account['soTaiKhoan']),
      accountName: _nonEmpty(account['chuTaiKhoan']),
      proofImageUrl: _nonEmpty(json['anhChuyenKhoanUrl']),
      rejectReason: _nonEmpty(json['lyDoTuChoi']),
      slowReview: json['chamDuyet'] == true,
      urgentBooking: json['datGap'] == true,
      confirmMinutes: json['soPhutXacNhan'] == null ? null : _toInt(json['soPhutXacNhan']),
      mucHanDuyet: _nonEmpty(json['mucHanDuyet']),
      hanXacNhanEpochMs: json['hanXacNhanEpochMs'] == null ? null : _toInt(json['hanXacNhanEpochMs']),
      gioMayChuEpochMs: json['gioMayChuEpochMs'] == null ? null : _toInt(json['gioMayChuEpochMs']),
      displayStatus: _nonEmpty(json['trangThaiHienThi']),
      statusLabel: _nonEmpty(json['nhanTrangThai']),
      nguoiHuy: _nonEmpty(json['nguoiHuy']),
      lyDoHuy: _nonEmpty(json['lyDoHuy']),
      canComplain: json['coTheKhieuNai'] == true,
      canComplainOverdue: json['coTheKhieuNaiChamDuyet'] == true,
      canComplainRejected: json['coTheKhieuNaiTuChoi'] == true,
      complainedRejected: json['daKhieuNaiTuChoi'] == true,
      paymentRejectReason: _nonEmpty(json['lyDoTuChoiThanhToan']),
      amountToRefund: json['soTienPhaiHoan'] == null ? null : _toInt(json['soTienPhaiHoan']),
      refundDeadline: _nonEmpty(json['hanHoan']),
      refundId: json['maHoanTien'] == null ? null : _toInt(json['maHoanTien']),
      refundDeclineReason: _nonEmpty(json['lyDoTuChoiHoan']),
      canComplainRefund: json['coTheKhieuNaiHoan'] == true,
      refundWindowLabel: _nonEmpty(json['hanHoanChu']),
      ownerPhone: _nonEmpty(json['soDienThoaiChuSan']),
      ownerPhone2: _nonEmpty(json['soDienThoaiPhuChuSan']),
    );
  }

  bool get isPaid => paymentStatus == 'success';
  bool get isCancelled => bookingStatus == 'cancelled';
  bool get isExpired =>
      !isPaid &&
      (bookingStatus == 'expired' ||
          paymentStatus == 'expired' ||
          paymentStatus == 'late_payment');
  /// Khách đã gửi ảnh, đợi chủ sân xác nhận.
  bool get isAwaitingOwner => paymentStatus == 'confirming';

  /// Lúc gửi ảnh ĐẦU TIÊN của lượt đang chờ duyệt (giờ Việt Nam, không múi giờ). Đây là mốc backend dùng để tính
  /// hạn xác nhận và quyết định đặt gấp (G9.C3). `proofs` mới nhất trước và ảnh đã duyệt/bị từ chối thuộc lượt cũ,
  /// nên lấy ảnh `pending` cũ nhất.
  DateTime? get firstPendingProofAt {
    final pending = proofs.where((p) => p.result == 'pending');
    if (pending.isEmpty) return null;
    return DateTime.tryParse(pending.last.sentAt.replaceFirst(' ', 'T'));
  }

  /// Còn có thể gửi thêm ảnh (chưa đủ số ảnh tối đa).
  bool get canSendMoreProofs => proofs.length < maxProofs;

  /// Còn đang chờ khách thanh toán.
  bool get isOpen => !isPaid && !isExpired && !isCancelled;
}
