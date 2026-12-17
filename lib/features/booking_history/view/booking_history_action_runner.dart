import 'package:flutter/material.dart';

import 'package:badminton_app/features/booking_history/model/booking_history_model.dart';
import 'package:badminton_app/features/booking_history/model/refund_model.dart';
import 'package:badminton_app/features/booking_history/view/booking_cancel_flow.dart';
import 'package:badminton_app/features/booking_history/view/booking_history_feedback.dart';
import 'package:badminton_app/features/booking_history/view/booking_history_links.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_actions.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_detail_sheet.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_refund_blocks.dart';
import 'package:badminton_app/features/booking_history/view/widgets/refund_account_sheet.dart';
import 'package:badminton_app/features/booking_history/viewmodel/booking_history_viewmodel.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Điều phối các thao tác của khách trên đơn ở màn Lịch đặt: hỏi xác nhận, hiện hộp thoại/toast, mở màn của
/// feature khác qua [BookingHistoryLinks], còn gọi mạng + trạng thái thì giao cho [BookingHistoryViewModel].
/// Không giữ state riêng; `State` của màn cấp [contextOf] và [isMounted] (context của màn, không phải của sheet).
class BookingHistoryActionRunner implements BookingActions {
  BookingHistoryActionRunner({
    required this.contextOf,
    required this.isMounted,
    required this.viewModel,
    required this.links,
    required this.onCancelBooking,
  });

  final BuildContext Function() contextOf;
  final bool Function() isMounted;
  final BookingHistoryViewModel viewModel;
  final BookingHistoryLinks links;

  /// `main.dart` đánh dấu đơn đã hủy trong danh sách đang giữ.
  final ValueChanged<Booking> onCancelBooking;

  BuildContext get _context => contextOf();

  late final HistoryFeedback _feedback = HistoryFeedback(contextOf: contextOf, isMounted: isMounted);
  late final BookingCancelFlow _cancelFlow = BookingCancelFlow(
    feedback: _feedback,
    viewModel: viewModel,
    onCancelBooking: onCancelBooking,
  );

  // BookingActions

  @override
  void showDetail(Booking booking) => showBookingDetailSheet(_context, booking, this);

  @override
  void review(Booking booking) => _review(booking);

  @override
  void editReview(Booking booking) => _editReview(booking);

  @override
  void deleteReview(Booking booking) => _deleteReview(booking);

  @override
  void scanCheckIn(Booking booking) => _scanCheckIn(booking);

  @override
  void complain(Booking booking) => _complain(booking);

  @override
  void cancel(Booking booking) => _cancelFlow.cancel(booking);

  @override
  void pay(Booking booking) => _pay(booking);

  @override
  void acceptCourtMove(Booking booking) => _acceptCourtMove(booking);

  @override
  void rejectCourtMove(Booking booking) => _rejectCourtMove(booking);

  @override
  void openRefundAccount(Booking booking) {
    final id = booking.apiId;
    if (id != null) _openRefundAccount(id, amount: booking.refundAmount);
  }

  @override
  void showRefundProof(String path) => showRefundProofDialog(_context, viewModel.resolveFileUrl(path));

  @override
  void openMyComplaints() => links.openMyComplaints(_context);

  @override
  void onConfirmCountdownZero() => viewModel.onConfirmCountdownZero();

  // ĐÁNH GIÁ SÂN (chỉ đơn backend báo `coTheDanhGia`)

  Future<void> _review(Booking booking) async {
    final apiId = booking.apiId;
    final venueId = booking.court.venueId;
    if (apiId == null || venueId == null) return;
    final sent = await links.openReview(
      _context,
      bookingId: apiId,
      venueId: venueId,
      venueName: booking.court.name,
    );
    if (!isMounted() || !sent) return;
    // Tải lại để đơn chuyển sang "Đã đánh giá ★" (daDanhGia/soSaoDanhGia).
    await viewModel.refreshQuiet();
  }

  /// Sửa đánh giá (trong 7 ngày): mở lại form với số sao + bình luận cũ.
  /// Gọi theo buổi đang giữ đánh giá (`reviewBookingId`; lịch cố định dùng chung 1 đánh giá).
  Future<void> _editReview(Booking booking) async {
    final reviewId = booking.reviewBookingId ?? booking.apiId;
    final venueId = booking.court.venueId;
    if (reviewId == null || venueId == null) return;
    final saved = await links.openReview(
      _context,
      bookingId: reviewId,
      venueId: venueId,
      venueName: booking.court.name,
      editing: true,
      initialStars: booking.reviewStars ?? 0,
      initialContent: booking.reviewContent,
    );
    if (!isMounted() || !saved) return;
    await viewModel.refreshQuiet();
  }

  /// Xoá đánh giá của mình (sau đó được đánh giá lại).
  Future<void> _deleteReview(Booking booking) async {
    final reviewId = booking.reviewBookingId ?? booking.apiId;
    final venueId = booking.court.venueId;
    if (reviewId == null || venueId == null) return;
    final confirmed = await showConfirmBox(
      _context,
      title: 'Xóa đánh giá của bạn?',
      message: 'Đánh giá sẽ bị xóa và điểm của sân được tính lại. Bạn vẫn có thể đánh giá lại sau.',
      confirmLabel: 'Xóa đánh giá',
      cancelLabel: 'Giữ lại',
      danger: true,
    );
    if (!confirmed || !isMounted()) return;
    final result = await viewModel.deleteReview(venueId: venueId, reviewId: reviewId);
    if (!isMounted()) return;
    switch (result.status) {
      case HistoryActionStatus.apiError:
        _feedback.actionError(result.error!, onRetry: () => _deleteReview(booking));
        return;
      case HistoryActionStatus.failed:
      case HistoryActionStatus.contactOwner:
        _feedback.message('Chưa xóa được đánh giá. Vui lòng thử lại.', kind: MessageKind.danger);
        return;
      case HistoryActionStatus.success:
        break;
    }
    _feedback.message('Đã xóa đánh giá của bạn.', kind: MessageKind.success);
    await viewModel.refreshQuiet();
  }

  // HOÀN TIỀN (G4.7) — chủ sân tự chuyển + gửi ảnh chứng từ; khách nhập TK nhận.

  Future<void> _openRefundAccount(int bookingId, {int amount = 0}) async {
    final saved = await showRefundAccountSheet(_context, bookingId: bookingId, refundAmount: amount);
    if (!isMounted() || !saved) return;
    _feedback.message('Đã lưu tài khoản nhận hoàn. Chủ sân sẽ chuyển khoản cho bạn.', kind: MessageKind.success);
    await viewModel.refreshQuiet();
  }

  // CHUYỂN SÂN (G9.E/G9.H)

  /// Khách đồng ý việc chủ sân chuyển sân (G9.H): chốt, sau đó không còn nút từ chối.
  Future<void> _acceptCourtMove(Booking booking) async {
    final id = booking.apiId;
    if (id == null || !booking.canAcceptCourtMove) return;
    final confirmed = await showConfirmBox(
      _context,
      title: 'Đồng ý chuyển sân?',
      content: Text('Bạn sẽ chơi ở ${booking.courtName ?? booking.court.name}'
          '${booking.movedFromCourt != null ? ' (thay cho ${booking.movedFromCourt})' : ''}. '
          'Sau khi đồng ý, bạn không thể từ chối chuyển sân nữa.'),
      confirmLabel: 'Đồng ý',
      cancelLabel: 'Xem lại',
      kind: MessageKind.question,
    );
    if (!confirmed || !isMounted()) return;
    final result = await viewModel.acceptCourtMove(id);
    switch (result.status) {
      case HistoryActionStatus.success:
        await viewModel.refreshQuiet();
        if (!isMounted()) return;
        _feedback.message('Đã ghi nhận bạn đồng ý việc chuyển sân.', kind: MessageKind.success);
      case HistoryActionStatus.apiError:
        final error = result.error!;
        if (error.isConnectionError) {
          _feedback.actionError(error, onRetry: () => _acceptCourtMove(booking));
          return;
        }
        await viewModel.refreshQuiet();
        if (!isMounted()) return;
        _feedback.message(error.message, kind: MessageKind.danger);
      case HistoryActionStatus.failed:
      case HistoryActionStatus.contactOwner:
        if (!isMounted()) return;
        _feedback.message('Chưa thể ghi nhận. Vui lòng thử lại.', kind: MessageKind.danger);
    }
  }

  Future<void> _rejectCourtMove(Booking booking) async {
    final id = booking.apiId;
    if (id == null || !booking.canRejectCourtMove) return;
    final confirmed = await showConfirmBox(
      _context,
      title: 'Từ chối chuyển sân?',
      content: const Text('Bạn sẽ được hủy các buổi đã chuyển và hoàn 100% tiền theo quy định. Bạn có muốn tiếp tục?'),
      confirmLabel: 'Từ chối chuyển sân',
      cancelLabel: 'Giữ sân mới',
      kind: MessageKind.warning,
      danger: true,
    );
    if (!confirmed || !isMounted()) return;
    final outcome = await viewModel.rejectCourtMove(id);
    switch (outcome.status) {
      case HistoryActionStatus.success:
        final result = outcome.value ?? const CancelResult();
        await viewModel.refreshQuiet();
        if (!isMounted()) return;
        await _cancelFlow.showCancelResult(result, movedRejection: true);
        if (!isMounted() || result.refundAmount <= 0) return;
        await _openRefundAccount(id, amount: result.refundAmount);
      case HistoryActionStatus.apiError:
        _feedback.actionError(outcome.error!, onRetry: () => _rejectCourtMove(booking), kind: MessageKind.danger);
      case HistoryActionStatus.failed:
      case HistoryActionStatus.contactOwner:
        if (!isMounted()) return;
        _feedback.message('Chưa thể từ chối chuyển sân. Vui lòng thử lại.', kind: MessageKind.danger);
    }
  }

  // QR CHECK-IN TẠI SÂN (G3.9) — backend quyết định đúng/sai (giờ máy chủ), app chỉ hiển thị theo mã lỗi

  Future<void> _scanCheckIn(Booking booking) async {
    final checkedIn = await links.startCheckIn(
      _context,
      bookingId: booking.apiId,
      title: '${booking.court.name}${booking.courtName == null ? '' : ' · ${booking.courtName}'}',
      subtitle: '${booking.timeSlot} - ${booking.endTimeSlot} · mã đơn ${booking.id}',
      movedToCourtName: booking.movedCourt ? booking.courtName : null,
    );
    if (!isMounted() || !checkedIn) return;
    await viewModel.refreshQuiet();
  }

  // KHIẾU NẠI (form duy nhất, admin xử lý): khách chọn lý do trong form, backend phân loại

  Future<void> _complain(Booking booking) async {
    final id = booking.apiId;
    if (id == null) return;
    final sent = await links.openComplaint(_context, bookingId: id, venueName: booking.court.name);
    if (!isMounted() || !sent) return;
    await viewModel.refreshQuiet();
  }

  // TIẾP TỤC THANH TOÁN TRỰC TUYẾN

  Future<void> _pay(Booking booking) async {
    if (booking.isCancelled) {
      _feedback.message('Lịch đặt này đã được hủy trước đó.', kind: MessageKind.warning);
      return;
    }

    if (!booking.canPay) {
      _feedback.message(
        booking.isPaid
            ? 'Bạn đã thanh toán lịch đặt này rồi.'
            : 'Lịch đặt này không cần thanh toán trên ứng dụng.',
      );
      return;
    }

    await links.openPayment(_context, booking);
    if (!isMounted()) return;

    // Tải lại để lấy mã giao dịch / thời gian thanh toán thật từ backend.
    await viewModel.refreshQuiet();
  }
}
