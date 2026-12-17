import 'package:badminton_app/shared/model/booking_model.dart';

/// Callback cập nhật trạng thái thanh toán của một lịch đặt trong danh sách
/// (do `main.dart` cấp cho màn thanh toán và màn lịch sử; feature đặt sân không dùng).
typedef BookingPaymentUpdate =
    void Function(
      Booking booking, {
      required String paymentStatus,
      required String paymentMethod,
      String? transactionId,
      DateTime? paidAt,
    });
