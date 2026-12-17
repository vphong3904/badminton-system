import 'package:flutter/material.dart';

import 'package:badminton_app/app/app_session_controller.dart';
import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/booking/view/screens/booking_screen.dart';
import 'package:badminton_app/features/booking_history/view/booking_history_links.dart';
import 'package:badminton_app/features/booking_history/viewmodel/booking_history_viewmodel.dart';
import 'package:badminton_app/features/checkin/view/checkin_flow.dart';
import 'package:badminton_app/features/complaint/view/screens/my_complaints_screen.dart';
import 'package:badminton_app/features/complaint/view/widgets/complaint_sheet.dart';
import 'package:badminton_app/features/payment/view/screens/payment_screen.dart';
import 'package:badminton_app/features/booking_history/view/widgets/refund_account_sheet.dart';
import 'package:badminton_app/features/profile/data/profile_repository.dart';
import 'package:badminton_app/features/venue/view/widgets/review_sheet.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/shared/network_error.dart';

/// Luồng đặt sân: ping máy chủ → đăng nhập → màn đặt sân → thanh toán, và các màn feature khác mà Lịch đặt cần mở.
/// Lắp ghép ở `app/` vì booking / payment / booking_history không import nhau.
class BookingLauncher {
  BookingLauncher({required this.contextOf, required this.session, required this.history});

  final BuildContext? Function() contextOf;
  final AppSessionController session;
  final BookingHistoryViewModel history;

  bool _checking = false;

  /// Nút "Đặt lịch": sân còn hoạt động → kiểm kết nối (`GET /gio-may-chu`, ~5 giây) → đăng nhập → màn chọn giờ.
  /// Lỗi kết nối thì **không chuyển màn**, hiện thẻ + banner đỏ đáy đúng loại (Thử lại chạy lại từ đầu).
  Future<void> tryBooking(Court court) async {
    var context = contextOf();
    if (context == null) return;
    if (!court.isActive) {
      ScaffoldMessenger.of(context).showSingleSnackBar(
        const SnackBar(
          duration: kBannerDuration,
          content: Text('Sân hiện không hoạt động. Vui lòng chọn sân khác.'),
        ),
      );
      return;
    }

    // Khách bấm liên tục: bỏ qua các lần bấm khi lần kiểm kết nối trước chưa xong.
    if (_checking) return;
    _checking = true;
    try {
      await ApiClient.ping();
    } on ApiException catch (error) {
      if (error.isConnectionError) {
        context = contextOf();
        if (context != null) handleNetworkError(context, error, onRetry: () => tryBooking(court));
        return;
      }
    } finally {
      _checking = false;
    }
    if (contextOf() == null) return;
    await _startBooking(court);
  }

  /// Kiểm tra đăng nhập + mở màn đặt sân, chạy sau khi đã `ping()` thành công
  Future<void> _startBooking(Court court) async {
    if (!await session.ensureLoggedIn()) return;
    final context = contextOf();
    if (context == null) return;

    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => BookingScreen(
          court: court,
          onBooked: history.addBooking,

          // Đặt xong: mở màn thanh toán thay cho màn xác nhận (feature đặt sân không import `payment`).
          openPayment: (context, booking) => Navigator.pushReplacement<void, void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => PaymentScreen(
                booking: booking,
                onPaymentUpdate: history.updatePayment,
                openComplaint: showComplaintSheet,
                openRefundAccount: showRefundAccountSheet,
                fromBooking: true,
              ),
            ),
          ),

          // Lưu SĐT vào tài khoản (feature đặt sân không import `profile`).
          saveAccountPhone: (phone) => const ProfileRepository().updatePhone(phone),
        ),
      ),
    );

    // Quay lại sau khi đặt/thanh toán: cập nhật lịch đặt từ máy chủ (ngầm, không nháy vòng xoay).
    if (contextOf() != null) history.loadMyBookings(background: true);
  }

  /// Màn của feature khác mà Lịch đặt cần mở: `booking_history` không import payment/complaint/venue/checkin.
  late final BookingHistoryLinks historyLinks = BookingHistoryLinks(
    openPayment: (context, booking) => Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PaymentScreen(
          booking: booking,
          onPaymentUpdate: history.updatePayment,
          openComplaint: showComplaintSheet,
          openRefundAccount: showRefundAccountSheet,
        ),
      ),
    ),
    openComplaint: showComplaintSheet,
    openMyComplaints: (context) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const MyComplaintsScreen()),
    ),
    openReview: showReviewSheet,
    startCheckIn: startQrCheckIn,
  );
}
