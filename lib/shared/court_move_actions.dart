import 'package:flutter/widgets.dart';

/// Kết quả khách từ chối chuyển sân (`POST /khach/dat-san/:id/tu-choi-chuyen-san`).
class CourtMoveRejectResult {
  /// Số tiền chủ sân phải hoàn (0 nếu đơn chưa thanh toán).
  final int refundAmount;
  final String? message;

  /// Có tiền hoàn → mời khách nhập tài khoản nhận hoàn.
  final bool canUpdateRefundAccount;

  const CourtMoveRejectResult({this.refundAmount = 0, this.message, this.canUpdateRefundAccount = false});
}

/// Các thao tác "chủ sân đã chuyển sân cho đơn của khách" (G9.E/G9.H) mà màn Thông báo cần nhưng thuộc về đơn đặt sân.
/// Là giao diện thuần: `booking` cài đặt, `main()` đăng ký ([register]); `notifications` chỉ biết giao diện này
/// nên không phải import `booking`/`history`.
abstract class CourtMoveActions {
  static CourtMoveActions? _current;

  static CourtMoveActions get current =>
      _current ?? (throw StateError('CourtMoveActions chưa được đăng ký trong main().'));

  static void register(CourtMoveActions actions) => _current = actions;

  /// Thời gian chủ sân có để hoàn tiền khi khách từ chối chuyển sân (vd "30 phút"), dùng trong lời nhắc.
  String get ownerRefundWindow;

  /// Mã các đơn đã bị chuyển sân nhưng KHÔNG còn đồng ý/từ chối được nữa (đã xử lý hoặc đã tới giờ).
  /// Ném lỗi nếu tải danh sách đơn thất bại — nơi gọi tự bỏ qua (backend vẫn kiểm tra lại khi khách bấm).
  Future<Set<int>> loadClosedMoveIds();

  /// Khách đồng ý chuyển sân. Ném `ApiException` khi lỗi (409: BOOKING_NOT_MOVED | BOOKING_STARTED | MOVE_ALREADY_ACCEPTED).
  Future<void> accept(int bookingId);

  /// Khách từ chối: huỷ các buổi đã bị chuyển + hoàn 100%. Ném `ApiException` khi lỗi (409: BOOKING_NOT_MOVED | BOOKING_STARTED...).
  Future<CourtMoveRejectResult> reject(int bookingId);

  /// Mở form nhập tài khoản nhận hoàn tiền của đơn [bookingId]. Trả true nếu khách đã lưu.
  Future<bool> openRefundAccount(BuildContext context, {required int bookingId, required int refundAmount});
}
