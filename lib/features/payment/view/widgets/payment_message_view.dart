import 'package:flutter/material.dart';

import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';

/// Màn thông báo giữa màn hình: icon, tiêu đề, nội dung, nút chính và (tuỳ chọn) nút khiếu nại.
/// Dùng khi không tải được hóa đơn, đơn đã hủy hoặc hết hạn thanh toán.
class PaymentMessageView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String buttonLabel;
  final VoidCallback onPressed;

  /// Nút khiếu nại hiện dưới nút chính (rộng 200); null = không có.
  final Widget? complaintButton;

  const PaymentMessageView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.onPressed,
    this.complaintButton,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: Colors.black38),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, color: paymentTextMuted),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: paymentGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(160, 44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
              ),
              child: Text(
                buttonLabel,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ),
            if (complaintButton != null) ...[
              const SizedBox(height: 10),
              SizedBox(width: 200, child: complaintButton),
            ],
          ],
        ),
      ),
    );
  }
}
