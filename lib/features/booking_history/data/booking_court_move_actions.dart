import 'package:flutter/widgets.dart';

import 'package:badminton_app/features/booking_history/data/booking_history_repository.dart';
import 'package:badminton_app/shared/model/booking_model.dart';
import 'package:badminton_app/shared/court_move_actions.dart';

/// Cài đặt [CourtMoveActions] bằng `BookingHistoryRepository` (đồng ý / từ chối chuyển sân của chủ sân).
/// Form nhập tài khoản nhận hoàn thuộc feature `booking_history` nên được truyền vào từ `main.dart`.
class BookingCourtMoveActions implements CourtMoveActions {
  BookingCourtMoveActions({required this.openRefundAccountForm});

  final Future<bool> Function(BuildContext context, {required int bookingId, required int refundAmount}) openRefundAccountForm;

  @override
  String get ownerRefundWindow => Booking.refundWindowOwnerCancel;

  @override
  Future<Set<int>> loadClosedMoveIds() async {
    final bookings = await BookingHistoryRepository.instance.fetchMyBookings(const []);
    return bookings
        .where((b) => b.movedCourt && !b.canRejectCourtMove && !b.canAcceptCourtMove && b.apiId != null)
        .map((b) => b.apiId!)
        .toSet();
  }

  @override
  Future<void> accept(int bookingId) => BookingHistoryRepository.instance.acceptCourtMove(bookingId);

  @override
  Future<CourtMoveRejectResult> reject(int bookingId) async {
    final result = await BookingHistoryRepository.instance.rejectCourtMove(bookingId);
    return CourtMoveRejectResult(
      refundAmount: result.refundAmount,
      message: result.message,
      canUpdateRefundAccount: result.canUpdateRefundAccount,
    );
  }

  @override
  Future<bool> openRefundAccount(BuildContext context, {required int bookingId, required int refundAmount}) =>
      openRefundAccountForm(context, bookingId: bookingId, refundAmount: refundAmount);
}
