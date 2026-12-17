import 'package:flutter/material.dart';

import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';

/// Hộp thông báo bo góc có icon bên trái (xanh/cam/đỏ tùy [color], [background]).
class PaymentNoticeBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color background;
  final Widget child;

  const PaymentNoticeBox({
    super.key,
    required this.icon,
    required this.color,
    required this.background,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 10),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Một dòng thông tin có ô icon xanh nhạt (thẻ đơn).
class PaymentInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const PaymentInfoRow({super.key, required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: paymentGreenLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: paymentGreen, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: paymentTextMuted, fontSize: 12)),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: const TextStyle(
                    color: paymentTextStrong,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Một cặp nhãn + giá trị trong thẻ QR (`strong` = nội dung chuyển khoản).
class PaymentInfoLine extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;

  const PaymentInfoLine({super.key, required this.label, required this.value, this.strong = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12)),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: strong ? 14.5 : 13.5,
                    fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                    color: strong ? paymentGreen : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Đếm ngược hạn chủ sân xác nhận: mm:ss (hoặc h:mm:ss khi ≥ 1 giờ).
String formatPaymentCountdown(int seconds) {
  final h = seconds ~/ 3600;
  final m = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
  final sec = (seconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$sec' : '$m:$sec';
}

/// Chuỗi ngày giờ backend ("2026-11-21 09:41:00" / ISO) → "09:41 21/11/2026"; lạ thì giữ nguyên (chỉ hiển thị).
String formatPaymentServerTime(String raw) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?').firstMatch(raw);
  if (match == null) return raw;
  final date = '${match.group(3)}/${match.group(2)}/${match.group(1)}';
  final hour = match.group(4);
  return hour == null ? date : '$hour:${match.group(5)} $date';
}

/// Dialog xem ảnh phóng to (ảnh chuyển khoản đã gửi / mã QR tải từ mạng).
void showPaymentImageDialog(BuildContext context, Widget image, {double padding = 12}) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.white,
      child: Padding(padding: EdgeInsets.all(padding), child: image),
    ),
  );
}
