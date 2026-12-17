import 'package:flutter/widgets.dart';

import 'package:badminton_app/shared/model/booking_model.dart';

/// Các màn của feature khác mà Lịch đặt cần mở (thanh toán, khiếu nại, đánh giá, check-in).
/// Do `main.dart` cấp để `booking_history` không import `payment`/`complaint`/`venue`/`checkin` (R10.3).
class BookingHistoryLinks {
  const BookingHistoryLinks({
    required this.openPayment,
    required this.openComplaint,
    required this.openMyComplaints,
    required this.openReview,
    required this.startCheckIn,
  });

  /// Mở màn thanh toán của [booking]; hoàn tất khi khách quay lại.
  final Future<void> Function(BuildContext context, Booking booking) openPayment;

  /// Mở form khiếu nại của đơn [bookingId]; trả true khi đã gửi.
  final Future<bool> Function(
    BuildContext context, {
    required int bookingId,
    required String venueName,
    bool atCancel,
  }) openComplaint;

  /// Mở màn "Khiếu nại của tôi".
  final void Function(BuildContext context) openMyComplaints;

  /// Mở form đánh giá sân (mới hoặc sửa); trả true khi đã gửi/lưu.
  final Future<bool> Function(
    BuildContext context, {
    required int bookingId,
    required int venueId,
    required String venueName,
    bool editing,
    int initialStars,
    String? initialContent,
  }) openReview;

  /// Mở luồng quét QR check-in; trả true khi check-in thành công.
  final Future<bool> Function(
    BuildContext context, {
    required int? bookingId,
    required String title,
    required String subtitle,
    String? movedToCourtName,
  }) startCheckIn;
}
