import 'package:flutter/material.dart';

import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_order_card.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Màn "Đặt lịch thành công" (chủ sân đã xác nhận): thẻ đơn, gợi ý đánh giá; đáy có "Khiếu nại" + "Hoàn tất".
class PaymentPaidView extends StatelessWidget {
  final Booking booking;
  final Invoice invoice;
  final PaymentComplaintButtonBuilder complaintButton;
  final VoidCallback onDone;

  const PaymentPaidView({
    super.key,
    required this.booking,
    required this.invoice,
    required this.complaintButton,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            children: [
              // Dấu tích trong vòng tròn xanh nhạt.
              Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(color: paymentGreenLight, shape: BoxShape.circle),
                  child: const Icon(Icons.check_rounded, size: 30, color: paymentGreen),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Đặt lịch thành công',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: paymentTextStrong),
              ),
              const SizedBox(height: 2),
              const Text(
                'Lịch đặt sân của bạn đã được xác nhận.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: paymentTextMuted),
              ),
              PaymentOrderCard(booking: booking, invoice: invoice),
              const SizedBox(height: 10),
              // Gợi ý đánh giá sân.
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: paymentGreenLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.star_outline_rounded, size: 16, color: paymentGreen),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Sau khi chơi xong, vào Lịch đặt sân → mở đơn → '
                        '"Đánh giá sân" để chấm sao và bình luận.',
                        style: TextStyle(fontSize: 12, height: 1.3, color: paymentTextStrong),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Nút nằm cố định ở đáy màn hình.
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, -2)),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(flex: 4, child: complaintButton(height: 44)),
                const SizedBox(width: 10),
                Expanded(
                  flex: 6,
                  child: SizedBox(
                    height: 44,
                    child: ElevatedButton(
                      onPressed: onDone,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: paymentGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text(
                        'Hoàn tất',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
