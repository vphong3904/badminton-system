import 'package:flutter/material.dart';

import 'package:badminton_app/features/payment/view/widgets/payment_common.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Dải đầu màn thanh toán: đếm ngược giữ chỗ (chưa gửi ảnh) hoặc đếm ngược hạn chủ sân xác nhận (đã gửi ảnh).
class PaymentCountdownHeader extends StatelessWidget {
  /// Đã gửi ảnh, đợi chủ sân xác nhận.
  final bool awaiting;

  /// Giây còn lại để chủ sân duyệt (chỉ dùng khi [awaiting]); null/0 → "Đang cập nhật…".
  final int? confirmRemaining;

  /// Giữ chỗ còn lại dạng "mm:ss" (chỉ dùng khi chưa gửi ảnh).
  final String holdCountdownText;

  const PaymentCountdownHeader({
    super.key,
    required this.awaiting,
    required this.confirmRemaining,
    required this.holdCountdownText,
  });

  @override
  Widget build(BuildContext context) {
    final left = confirmRemaining;
    return Container(
      width: double.infinity,
      color: awaiting ? paymentOrangeSoft : paymentGreenLight,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: awaiting
          ? Column(
              children: [
                const Text(
                  Booking.awaitingConfirmLabel,
                  style: TextStyle(color: paymentOrange, fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    // G11.J8.4: hạn về 0, chờ máy chủ chốt (tự hủy nếu quá hạn).
                    left != null && left > 0
                        ? 'Còn ${formatPaymentCountdown(left)} để chủ sân xác nhận'
                        : 'Đang cập nhật…',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: paymentOrange,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                const Text(
                  'Đơn của bạn còn được giữ chỗ trong',
                  style: TextStyle(color: paymentGreen, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  holdCountdownText,
                  style: const TextStyle(color: paymentGreen, fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ],
            ),
    );
  }
}
