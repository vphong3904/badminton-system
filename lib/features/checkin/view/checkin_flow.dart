import 'package:flutter/material.dart';

import 'package:badminton_app/features/checkin/view/screens/qr_scan_screen.dart';
import 'package:badminton_app/features/checkin/viewmodel/checkin_viewmodel.dart';
import 'package:badminton_app/shared/app_message_box.dart';

/// Luồng "Quét QR check-in" (G3.9): mở camera → gửi mã lên backend → hiện kết quả theo mã lỗi.
/// Trả true khi đơn đã ở trạng thái check-in (vừa check-in xong HOẶC đã check-in từ trước) để màn gọi tải lại danh sách.
/// Việc kiểm tra QR/cửa sổ giờ do backend quyết định (giờ máy chủ); app chỉ hiển thị.
///
/// R4.2: không import `booking` — nơi gọi truyền mã đơn và nhãn hiển thị.
/// [bookingId] mã đơn (null → không làm gì), [title] tiêu đề màn quét (tên cơ sở · tên sân),
/// [subtitle] dòng phụ (giờ chơi · mã đơn), [movedToCourtName] tên sân mới nếu chủ sân đã chuyển sân cho đơn.
Future<bool> startQrCheckIn(
  BuildContext context, {
  required int? bookingId,
  required String title,
  required String subtitle,
  String? movedToCourtName,
}) async {
  if (bookingId == null) return false;
  final vm = CheckInViewModel();
  try {
    while (context.mounted) {
      final raw = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => QrScanScreen(title: title, subtitle: subtitle),
        ),
      );
      if (raw == null || !context.mounted) return false; // khách tự thoát màn quét

      final qr = vm.parseQr(raw);
      if (qr == null) {
        // QR không phải của hệ thống (vd quét nhầm QR chuyển khoản): không cần gọi máy chủ.
        final again = await _askRetry(
          context,
          title: 'Mã QR không hợp lệ',
          message: 'Đây không phải mã QR check-in. Vui lòng quét đúng mã QR được dán tại sân.',
        );
        if (!again) return false;
        continue;
      }

      final outcome = await _withLoading(context, () => vm.checkIn(bookingId, qr));
      if (!context.mounted) return outcome.isCheckedIn;
      if (outcome.status == CheckInStatus.success) {
        await showSuccessBox(
          context,
          title: 'Check-in thành công',
          message: 'Bạn đã check-in. Chúc bạn chơi vui vẻ!',
          buttonLabel: 'Xong',
        );
        return true;
      }
      switch (await _showOutcome(context, outcome, movedToCourtName: movedToCourtName)) {
        case _Next.retry:
          continue;
        case _Next.done:
          return true;
        case _Next.close:
          return false;
      }
    }
    return false;
  } finally {
    vm.dispose();
  }
}

enum _Next { retry, done, close }

Future<T> _withLoading<T>(BuildContext context, Future<T> Function() task) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    return await task();
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

Future<bool> _askRetry(BuildContext context, {required String title, required String message}) async {
  final again = await showAppMessageBox<bool>(
    context,
    kind: MessageKind.warning,
    title: title,
    message: message,
    actions: const [
      MessageAction<bool>(label: 'Đóng', value: false, style: MessageActionStyle.secondary),
      MessageAction<bool>(label: 'Quét lại', value: true, icon: Icons.qr_code_scanner_rounded),
    ],
  );
  return again == true;
}

Future<_Next> _retryOrClose(BuildContext context, {required String title, required String message}) async =>
    await _askRetry(context, title: title, message: message) ? _Next.retry : _Next.close;

/// Thông báo theo kết quả (mã lỗi backend). Câu chữ nhìn từ phía khách: chuyện gì xảy ra + làm gì tiếp.
Future<_Next> _showOutcome(BuildContext context, CheckInOutcome outcome, {String? movedToCourtName}) async {
  switch (outcome.status) {
    case CheckInStatus.invalidQr:
      return _retryOrClose(
        context,
        title: 'Mã QR không hợp lệ',
        message: 'Mã này không dùng để check-in được. Vui lòng quét đúng mã QR được dán tại sân.',
      );

    case CheckInStatus.outdatedQr:
      return _retryOrClose(
        context,
        title: 'Mã QR đã cũ',
        message: 'Chủ sân đã đổi mã QR mới. Vui lòng quét mã QR mới đang dán tại sân.',
      );

    case CheckInStatus.wrongCourt:
      return _retryOrClose(
        context,
        title: 'Không đúng sân đã đặt',
        message: movedToCourtName != null
            ? 'Đơn của bạn đã được chuyển sang $movedToCourtName. Vui lòng quét mã QR tại sân mới.'
            : 'Mã QR này thuộc sân khác. Vui lòng quét mã QR tại đúng sân bạn đã đặt.',
      );

    case CheckInStatus.notOwner:
      await showErrorBox(
        context,
        title: 'Không phải đơn của bạn',
        message: 'Bạn chỉ check-in được đơn do chính mình đặt. Hãy đăng nhập đúng tài khoản đã đặt sân.',
      );
      return _Next.close;

    case CheckInStatus.notPaid:
      // G17: đơn chờ chủ sân duyệt thanh toán không check-in được bằng QR (không còn tự xác nhận đơn) → hiện thông điệp của BE.
      await showInfoBox(
        context,
        kind: MessageKind.warning,
        title: 'Chưa check-in được',
        message: outcome.message.trim().isNotEmpty
            ? outcome.message
            : 'Đơn đang chờ chủ sân duyệt thanh toán nên chưa thể check-in.',
      );
      return _Next.close;

    case CheckInStatus.notEligible:
      await showErrorBox(
        context,
        title: 'Đơn không check-in được',
        message: 'Đơn này đã hủy, hết hạn hoặc không còn hiệu lực nên không thể check-in. '
            'Nếu bạn nghĩ đây là nhầm lẫn, hãy liên hệ chủ sân.',
      );
      return _Next.close;

    case CheckInStatus.tooEarly:
      await showInfoBox(
        context,
        kind: MessageKind.warning,
        title: 'Chưa đến giờ check-in',
        message: 'Bạn có thể check-in từ ${outcome.openMinutes ?? 30} phút trước giờ chơi. Vui lòng quay lại gần giờ nhé.',
      );
      return _Next.close;

    case CheckInStatus.tooLate:
      await showInfoBox(
        context,
        kind: MessageKind.warning,
        title: 'Đã qua giờ chơi',
        message: 'Đơn đã qua giờ chơi, không thể check-in.',
      );
      return _Next.close;

    case CheckInStatus.alreadyCheckedIn:
      await showInfoBox(
        context,
        title: 'Đơn đã check-in',
        message: 'Đơn này đã được check-in trước đó, bạn không cần quét lại.',
      );
      return _Next.done; // để màn lịch sử tải lại và cập nhật nút

    case CheckInStatus.connectionError:
      // Hai thông điệp lỗi kết nối chuẩn (G11.I13); hỏi quét lại vì mã QR vừa quét chưa được gửi đi.
      return _retryOrClose(
        context,
        title: outcome.networkTitle ?? 'Chưa check-in được',
        message: outcome.networkDescription ?? 'Vui lòng thử lại.',
      );

    case CheckInStatus.success:
    case CheckInStatus.failed:
      await showErrorBox(context, title: 'Chưa check-in được', message: outcome.message);
      return _Next.close;
  }
}
