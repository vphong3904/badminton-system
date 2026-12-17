import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/checkin/data/checkin_repository.dart';
import 'package:badminton_app/features/checkin/model/checkin_model.dart';

/// Kết quả check-in, đã phân loại theo mã lỗi backend (`ApiException.code`) để View chọn thông điệp.
enum CheckInStatus {
  success,
  invalidQr, // QR_INVALID
  outdatedQr, // QR_OUTDATED
  wrongCourt, // WRONG_COURT
  notOwner, // NOT_BOOKING_OWNER
  notPaid, // BOOKING_NOT_PAID (đơn chờ chủ sân duyệt thanh toán)
  notEligible, // BOOKING_NOT_ELIGIBLE
  tooEarly, // OUT_OF_WINDOW, viTri = qua_som
  tooLate, // OUT_OF_WINDOW còn lại
  alreadyCheckedIn, // ALREADY_CHECKED_IN
  connectionError, // mất mạng / không tới được máy chủ
  failed, // lỗi khác
}

class CheckInOutcome {
  final CheckInStatus status;

  /// Thông điệp của backend (dùng cho `notPaid` và `failed`).
  final String message;

  /// `moSomPhut` khi [status] = tooEarly: được check-in từ bấy nhiêu phút trước giờ chơi.
  final int? openMinutes;

  /// Hai thông điệp lỗi kết nối chuẩn (G11.I13) khi [status] = connectionError.
  final String? networkTitle;
  final String? networkDescription;

  const CheckInOutcome(this.status, {this.message = '', this.openMinutes, this.networkTitle, this.networkDescription});

  /// Đơn đã ở trạng thái check-in (vừa xong hoặc từ trước) → màn gọi tải lại danh sách.
  bool get isCheckedIn => status == CheckInStatus.success || status == CheckInStatus.alreadyCheckedIn;

  /// Sai mã QR / mất mạng: hỏi khách có quét lại không (mã vừa quét chưa dùng được).
  bool get canRetryScan =>
      status == CheckInStatus.invalidQr ||
      status == CheckInStatus.outdatedQr ||
      status == CheckInStatus.wrongCourt ||
      status == CheckInStatus.connectionError;
}

/// Logic check-in bằng QR (G3.9): phân tích nội dung QR, gọi check-in, trả kết quả theo mã lỗi.
/// Việc kiểm tra QR/cửa sổ giờ do backend quyết định (giờ máy chủ); app chỉ hiển thị.
/// Không dùng `BuildContext`: hộp thoại, vòng quét lại do View ([startQrCheckIn]) đảm nhiệm.
class CheckInViewModel extends ChangeNotifier {
  CheckInViewModel({CheckInRepository? repository}) : _repo = repository ?? const CheckInRepository();

  final CheckInRepository _repo;

  bool _checking = false;

  /// Đang gửi mã lên máy chủ.
  bool get checking => _checking;

  /// Phân tích nội dung QR quét được; null nếu không phải QR check-in của hệ thống
  /// (vd quét nhầm QR chuyển khoản) — không cần gọi máy chủ.
  CheckInQr? parseQr(String? raw) => CheckInQr.tryParse(raw);

  /// Gửi check-in cho đơn [bookingId] với [qr] đã quét.
  Future<CheckInOutcome> checkIn(int bookingId, CheckInQr qr) async {
    _checking = true;
    notifyListeners();
    try {
      await _repo.checkIn(bookingId, qr);
      return const CheckInOutcome(CheckInStatus.success);
    } on ApiException catch (error) {
      return _fromError(error);
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  CheckInOutcome _fromError(ApiException error) {
    switch (error.code) {
      case 'QR_INVALID':
        return const CheckInOutcome(CheckInStatus.invalidQr);
      case 'QR_OUTDATED':
        return const CheckInOutcome(CheckInStatus.outdatedQr);
      case 'WRONG_COURT':
        return const CheckInOutcome(CheckInStatus.wrongCourt);
      case 'NOT_BOOKING_OWNER':
        return const CheckInOutcome(CheckInStatus.notOwner);
      case 'BOOKING_NOT_PAID':
        return CheckInOutcome(CheckInStatus.notPaid, message: error.message);
      case 'BOOKING_NOT_ELIGIBLE':
        return const CheckInOutcome(CheckInStatus.notEligible);
      case 'OUT_OF_WINDOW':
        // G17: bỏ `qua_tre`; được check-in từ `moSomPhut` trước giờ chơi đến hết giờ kết thúc (`qua_gio_choi`).
        if (error.data?['viTri'] == 'qua_som') {
          final open = error.data?['moSomPhut'];
          return CheckInOutcome(CheckInStatus.tooEarly, openMinutes: open is num ? open.toInt() : int.tryParse('${open ?? ''}'));
        }
        return const CheckInOutcome(CheckInStatus.tooLate);
      case 'ALREADY_CHECKED_IN':
        return const CheckInOutcome(CheckInStatus.alreadyCheckedIn);
      default:
        if (error.isConnectionError) {
          return CheckInOutcome(
            CheckInStatus.connectionError,
            networkTitle: error.networkTitle,
            networkDescription: error.networkDescription,
          );
        }
        return CheckInOutcome(CheckInStatus.failed, message: error.message);
    }
  }
}
