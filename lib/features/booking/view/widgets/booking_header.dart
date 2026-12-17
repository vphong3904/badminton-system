import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/booking/view/widgets/booking_style.dart';

/// Ô chọn (ngày / khung giờ) dạng nhãn + hộp bấm được.
class BookingSelector extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  const BookingSelector({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 15)),
        const SizedBox(height: 8),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FA),
              border: Border.all(color: BookingStyle.lineColor),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                ),
                Icon(icon, color: Colors.black87),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Quy định của cơ sở: giờ đặt tối thiểu và thời gian đến trễ tối đa
/// Phải hiển thị trước khi khách đặt
class BookingRuleNotice extends StatelessWidget {
  /// Số phút đặt tối thiểu của cơ sở (tính theo cụm).
  final int minMinutes;

  const BookingRuleNotice({super.key, required this.minMinutes});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        border: Border.all(color: BookingStyle.lineColor),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Đặt tối thiểu $minMinutes phút (tính theo cụm các ô liền nhau cùng sân). '
            'Có thể chọn nhiều sân, nhiều khung giờ trong cùng một ngày.',
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Chú thích màu các ô: trống / đã đặt / khoá / đã chọn.
class BookingLegend extends StatelessWidget {
  const BookingLegend({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(String label, Color fill, {Color? border}) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.rectangle,
              border: Border.all(color: border ?? fill, width: 1.5),
            ),
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 14)),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 18,
        runSpacing: 6,
        children: [
          item('Trống', Colors.white),
          item('Đã đặt', BookingStyle.bookedColor),
          item('Khoá', BookingStyle.lockedColor),
          item('Đã chọn', AppTheme.primaryColor),
        ],
      ),
    );
  }
}
