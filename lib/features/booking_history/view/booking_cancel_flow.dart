import 'package:flutter/material.dart';

import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/booking_history/model/booking_history_model.dart';
import 'package:badminton_app/features/booking_history/model/refund_model.dart';
import 'package:badminton_app/features/booking_history/view/booking_history_feedback.dart';
import 'package:badminton_app/features/booking_history/view/widgets/cancel_refund_notice.dart';
import 'package:badminton_app/features/booking_history/view/widgets/refund_account_sheet.dart';
import 'package:badminton_app/features/booking_history/viewmodel/booking_history_viewmodel.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Luồng hủy đặt sân: xem trước tiền hoàn → hỏi xác nhận → thu tài khoản nhận hoàn → hủy → hiện kết quả.
/// Gọi mạng + trạng thái do [BookingHistoryViewModel]; ở đây chỉ hiện hộp thoại theo kết quả trả về.
class BookingCancelFlow {
  BookingCancelFlow({required this.feedback, required this.viewModel, required this.onCancelBooking});

  final HistoryFeedback feedback;
  final BookingHistoryViewModel viewModel;

  /// `main.dart` đánh dấu đơn đã hủy trong danh sách đang giữ.
  final ValueChanged<Booking> onCancelBooking;

  BuildContext get _context => feedback.contextOf();
  bool get _mounted => feedback.isMounted();

  /// Hộp thông tin trường hợp B (§4): đã gửi ảnh chuyển khoản, chờ chủ sân duyệt → KHÔNG hủy được, liên hệ chủ sân.
  Future<void> _showContactOwnerBox(Booking booking, {String? phone, String? phone2}) async {
    final main = (phone ?? booking.ownerPhone)?.trim() ?? '';
    final extra = (phone2 ?? booking.ownerPhone2)?.trim() ?? '';
    final lines = <String>[
      'Bạn đã gửi ảnh chuyển khoản vui lòng liên hệ chủ sân để được hủy',
      if (main.isNotEmpty) 'Số điện thoại chủ sân: $main',
      if (extra.isNotEmpty) 'Số điện thoại phụ: $extra',
    ];
    await showInfoBox(
      _context,
      title: 'Chưa thể hủy lịch đặt',
      message: lines.join('\n'),
      buttonLabel: 'Đóng',
    );
  }

  /// [retry] = true khi bấm Thử lại sau lỗi kết nối: bỏ qua hỏi lại, gửi lại đúng yêu cầu hủy với
  /// [presetRefund] (tài khoản nhận hoàn khách đã nhập, không bắt nhập lại).
  Future<void> cancel(Booking booking, {bool retry = false, RefundAccountInput? presetRefund}) async {
    if (booking.isCancelled) return;

    // G11.G1 (§4B): đã gửi ảnh, chờ chủ sân duyệt → chỉ hiện hộp thông tin, KHÔNG gọi xem trước/hủy.
    if (booking.displayStatus == 'awaiting_owner_approval') {
      await _showContactOwnerBox(booking);
      return;
    }

    // Đơn đã tạo trên backend: hỏi backend trước để cảnh báo ĐÚNG trường hợp hoàn tiền (100% / 50% / không hoàn).
    final apiId = booking.apiId;
    CancelPreview? preview;
    if (apiId != null && !retry) {
      final previewResult = await viewModel.previewCancel(apiId);
      if (!_mounted) return;
      switch (previewResult.status) {
        case HistoryActionStatus.success:
          preview = previewResult.value;
        case HistoryActionStatus.contactOwner:
          // Backend phát hiện đơn vừa chuyển sang chờ duyệt (app chưa kịp cập nhật): cùng hộp thông tin.
          await _showContactOwnerBox(
            booking,
            phone: previewResult.ownerPhone,
            phone2: previewResult.ownerPhone2,
          );
          await viewModel.refreshQuiet();
          return;
        case HistoryActionStatus.apiError:
          feedback.actionError(previewResult.error!, onRetry: () => cancel(booking));
          return;
        case HistoryActionStatus.failed:
          feedback.message('Chưa kiểm tra được chính sách hoàn tiền. Bạn thử lại sau ít phút nhé.', kind: MessageKind.danger);
          return;
      }
    }

    // G11.G2 (§4): tiêu đề + nút thống nhất; dòng mô tả theo từng trường hợp A/C/D/E do CancelRefundNotice dựng.
    final confirmed = retry || await showConfirmBox(
      _context,
      title: 'Bạn có chắc chắn muốn hủy lịch đặt',
      content: _cancelWarning(preview),
      confirmLabel: 'Có',
      cancelLabel: 'Không',
      kind: MessageKind.warning,
      danger: true,
    );

    // Chỉ khi khách đồng ý mới hủy.
    if (!confirmed || !_mounted) return;

    // Đơn được hoàn tiền → BẮT BUỘC nhập tài khoản nhận (ngân hàng, số tài khoản, tên chủ TK) trước khi hủy.
    RefundAccountInput? refundAccount = presetRefund;
    if (!retry && apiId != null && preview != null && preview.refundAmount > 0) {
      refundAccount = await showRefundAccountCollectSheet(_context, refundAmount: preview.refundAmount);
      if (refundAccount == null || !_mounted) return; // khách quay lại → không hủy
    }

    var result = const CancelResult();
    if (apiId != null) {
      final cancelResult = await viewModel.cancelBooking(apiId, refundAccount: refundAccount);
      if (!_mounted) return;
      switch (cancelResult.status) {
        case HistoryActionStatus.success:
          result = cancelResult.value ?? const CancelResult();
        case HistoryActionStatus.contactOwner:
          await _showContactOwnerBox(
            booking,
            phone: cancelResult.ownerPhone,
            phone2: cancelResult.ownerPhone2,
          );
          await viewModel.refreshQuiet();
          return;
        case HistoryActionStatus.apiError:
          feedback.actionError(
            cancelResult.error!,
            onRetry: () => cancel(booking, retry: true, presetRefund: refundAccount),
          );
          return;
        case HistoryActionStatus.failed:
          feedback.message('Chưa hủy được lịch đặt. Vui lòng thử lại.', kind: MessageKind.danger);
          return;
      }
    }

    onCancelBooking(booking);
    viewModel.clearFilterCache();

    // G11.G3: tải lại để hiện trạng thái hoàn tiền thật từ backend (cả filter đang xem).
    await viewModel.refreshAll();
    if (!_mounted) return;

    if (apiId == null) {
      feedback.message('Đã hủy lịch đặt sân.', kind: MessageKind.success);
      return;
    }
    await showCancelResult(result);
  }

  /// Nội dung cảnh báo theo từng trường hợp (số liệu do backend tính, app chỉ hiển thị).
  Widget _cancelWarning(CancelPreview? preview) {
    final sessions = preview?.sessionCount ?? 1;
    return CancelRefundNotice(
      preview: preview,
      intro: sessions > 1
          ? 'Hủy $sessions buổi còn lại của lịch cố định và giải phóng sân.'
          : 'Lịch đặt sẽ được hủy và sân được nhả lại cho người khác.',
      unpaidMessage: 'Bạn chưa thanh toán nên không mất khoản phí nào.',
      noRefundMessage: 'Sau khi đồng ý, lịch đặt sẽ bị hủy và không thể khôi phục.',
    );
  }

  /// Kết quả hủy. Không còn nút khiếu nại ở đây: khi quá hạn hoàn tiền (huỷ do khách: 48 giờ) mà chủ sân chưa
  /// hoàn, khách bấm nút "Khiếu nại" của đơn và chọn lý do "Chủ sân chậm hoàn tiền".
  Future<void> showCancelResult(CancelResult result, {bool movedRejection = false}) async {
    final String detail;
    if (result.refundAmount > 0) {
      final refundWindow = movedRejection
          ? Booking.refundWindowOwnerCancel
          : Booking.refundWindowCustomerCancel;
      detail =
          'Chủ sân sẽ hoàn lại ${formatMoney(result.refundAmount)} (${result.refundPercent}%) cho bạn '
          'trong vòng $refundWindow. '
          'Bạn sẽ nhận được thông báo ngay khi chủ sân chuyển khoản. '
          'Nếu quá hạn mà chưa nhận được tiền, bạn có thể bấm "Khiếu nại" ở đơn này.';
    } else if (result.paid) {
      detail = result.message ??
          'Vì hủy khi còn dưới 12 giờ nên đơn này không được hoàn tiền theo chính sách của sân.';
    } else {
      detail = 'Lịch đặt đã được hủy và sân đã được nhả lại cho người khác.';
    }

    await showAppMessageBox<String>(
      _context,
      kind: MessageKind.success,
      title: 'Đã hủy lịch đặt sân',
      message: detail,
      actions: const [MessageAction<String>(label: 'Đã hiểu', value: 'ok')],
    );
  }
}
