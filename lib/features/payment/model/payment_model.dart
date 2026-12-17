import 'dart:typed_data';

import 'package:badminton_app/core/network/api_client.dart' show ApiException;

/// Ảnh chuyển khoản tối đa 5MB (khớp backend).
const int maxProofImageBytes = 5 * 1024 * 1024;

/// Kết quả chọn ảnh chuyển khoản từ thư viện ([ProofPickResult]).
enum ProofPickStatus {
  /// Đã chọn ảnh hợp lệ ([ProofPickResult.image] có giá trị).
  picked,

  /// Khách đóng bộ chọn ảnh, không làm gì.
  cancelled,

  /// Không phải PNG/JPG/WEBP.
  badFormat,

  /// Ảnh lớn hơn [maxProofImageBytes].
  tooLarge,

  /// Không đọc được thư viện ảnh (thường do chưa cấp quyền).
  noPermission,
}

/// Ảnh chuyển khoản khách vừa chọn (chưa gửi).
class ProofImage {
  final String name;
  final Uint8List bytes;

  const ProofImage({required this.name, required this.bytes});
}

class ProofPickResult {
  final ProofPickStatus status;
  final ProofImage? image;

  const ProofPickResult(this.status, [this.image]);
}

/// Kết quả nút "Tải QR" (lưu ảnh QR vào thư viện ảnh của máy).
enum QrSaveStatus {
  saved,

  /// Không có ảnh QR (không tạo được / tải về lỗi).
  noImage,

  /// Khách không cấp quyền lưu ảnh.
  noPermission,
  failed,

  /// Đang lưu dở: bỏ qua.
  ignored,
}

/// Kết cục một lần bấm "Gửi ảnh xác nhận" / "Kiểm tra lại" ([PaymentViewModel.checkPayment]).
enum PaymentCheckStatus {
  /// Đang gửi dở, đơn đã đóng hoặc màn đã đóng: bỏ qua.
  ignored,

  /// Chưa chọn ảnh (ô tải ảnh viền đỏ): View báo cảnh báo.
  missingImage,

  /// Đã gửi ảnh: View hiện hộp thành công ([PaymentCheckResult.confirmNotice]) rồi về tab Lịch đặt.
  sent,

  /// 409 `PROOF_LIMIT`: đã đủ số ảnh tối đa. View báo cảnh báo [PaymentCheckResult.message].
  uploadLimit,

  /// Mất kết nối: View hiện banner đỏ với [PaymentCheckResult.error]; giữ nguyên ảnh đã chọn.
  connectionError,

  /// Lỗi khác khi gửi ảnh: View báo [PaymentCheckResult.message].
  uploadFailed,

  /// Chỉ làm mới trạng thái (không có ảnh mới) mà chủ sân chưa xác nhận: View báo "chờ thêm chút nhé".
  stillWaiting,

  /// Đã làm mới, không có gì cần báo.
  refreshed,
}

/// Kết cục [PaymentViewModel.checkPayment]. Văn bản/hộp thoại do View quyết định theo [status].
class PaymentCheckResult {
  final PaymentCheckStatus status;

  /// Câu lỗi đọc được (`uploadLimit`, `uploadFailed`).
  final String? message;

  /// Lỗi kết nối (`connectionError`) để View hiện banner đỏ.
  final ApiException? error;

  /// Câu mô tả hạn chủ sân duyệt (`sent`), đã tính theo hóa đơn mới nhất; rỗng nếu chưa có hóa đơn.
  final String confirmNotice;

  const PaymentCheckResult(this.status, {this.message, this.error, this.confirmNotice = ''});
}

/// Kết cục [PaymentViewModel.cancelBooking].
enum PaymentCancelStatus {
  /// Đã hủy: View không thoát màn, banner "Bạn đã hủy lịch đặt" hiện từ [PaymentViewModel.cancelledByMe].
  cancelled,

  /// 409 `PAYMENT_CONFIRMING`: khách vừa gửi ảnh (hoặc từ máy khác) → không tự hủy được, View mời liên hệ chủ sân
  /// ([PaymentCancelResult.ownerPhone]/[PaymentCancelResult.ownerPhone2]) rồi gọi `refresh()`.
  paymentConfirming,

  /// Mất kết nối: View hiện banner đỏ [PaymentCancelResult.error].
  connectionError,

  /// Lỗi nghiệp vụ: View báo cảnh báo [PaymentCancelResult.message] rồi gọi `refresh()`.
  failed,

  /// Lỗi không đọc được phản hồi: View báo lỗi chung.
  unexpected,

  /// Đang hủy dở hoặc màn đã đóng: bỏ qua.
  ignored,
}

class PaymentCancelResult {
  final PaymentCancelStatus status;
  final String? message;
  final ApiException? error;
  final String? ownerPhone;
  final String? ownerPhone2;

  const PaymentCancelResult(this.status, {this.message, this.error, this.ownerPhone, this.ownerPhone2});
}
