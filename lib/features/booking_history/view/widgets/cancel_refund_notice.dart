import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/booking_history/model/refund_model.dart';

/// Nội dung hộp thoại hủy của đơn đặt sân: hiện đúng trường hợp hoàn 100% / 50% / không hoàn.
/// Số liệu do backend tính (`CancelPreview`), app chỉ hiển thị. Chính sách: trên 24 giờ hoàn 100% · 12–24 giờ hoàn 50% · dưới 12 giờ không hoàn.
/// Đổi số giờ (có phần thập phân, backend làm tròn 0,1 giờ) thành "X giờ Y phút" / "X giờ" / "Y phút" — không hiện số thập phân.
String _formatHoursMinutes(double hours) {
  final total = (hours * 60).round();
  if (total <= 0) return '0 phút';
  final h = total ~/ 60;
  final m = total % 60;
  if (h == 0) return '$m phút';
  if (m == 0) return '$h giờ';
  return '$h giờ $m phút';
}

class CancelRefundNotice extends StatelessWidget {
  final CancelPreview? preview;

  /// Câu mở đầu (vd "Lịch đặt sẽ được hủy và sân được nhả lại cho người khác.").
  final String intro;

  /// Hiện khi chưa thanh toán gì (không có tiền để hoàn).
  final String unpaidMessage;

  /// Câu cuối khi KHÔNG có tiền hoàn nhưng đã thanh toán.
  final String noRefundMessage;

  /// Từ chỉ mốc thời gian: mặc định "giờ chơi".
  final String timeWord;

  const CancelRefundNotice({
    super.key,
    required this.preview,
    required this.intro,
    required this.unpaidMessage,
    required this.noRefundMessage,
    this.timeWord = 'giờ chơi',
  });

  @override
  Widget build(BuildContext context) {
    final data = preview;
    // Không có số liệu từ backend (đơn chưa lưu trên máy chủ): chỉ nói câu mở đầu, KHÔNG khẳng định "không mất phí".
    if (data == null) return Text(intro);
    // Chưa thanh toán (backend báo daThanhToan=false) → mới được nói "không mất khoản phí nào".
    if (!data.paid) {
      return Text('$intro\n$unpaidMessage');
    }

    final hours = data.hoursLeft;
    final timeLeft = hours <= 0
        ? 'Đã quá giờ bắt đầu'
        : 'Còn ${_formatHoursMinutes(hours)} tới $timeWord';

    final Color color;
    final IconData icon;
    final String headline;
    final String detail;
    if (data.refundPercent >= 100) {
      color = const Color(0xFF2FA672);
      icon = Icons.check_circle_outline;
      headline = 'Hoàn 100% = ${formatMoney(data.refundAmount)}';
      detail = 'Hủy trước $timeWord trên ${data.freeHours} giờ.';
    } else if (data.refundPercent > 0) {
      color = Colors.orange.shade800;
      icon = Icons.warning_amber_rounded;
      headline = 'Chỉ hoàn ${data.refundPercent}% = ${formatMoney(data.refundAmount)}';
      detail = 'Hủy trước $timeWord ${data.halfHours}–${data.freeHours} giờ. '
          'Bạn mất ${formatMoney(data.totalPaid - data.refundAmount)}.';
    } else {
      color = AppTheme.danger;
      icon = Icons.error_outline;
      headline = 'KHÔNG được hoàn tiền (0đ)';
      detail = 'Hủy trước $timeWord dưới ${data.halfHours} giờ. '
          'Bạn mất toàn bộ ${formatMoney(data.totalPaid)} đã thanh toán.';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(intro),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            border: Border.all(color: color.withValues(alpha: 0.5)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      headline,
                      style: TextStyle(color: color, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text('$timeLeft. $detail', style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          data.refundAmount > 0
              ? 'Sau khi đồng ý, yêu cầu hoàn tiền sẽ được gửi đến chủ sân. Bạn chỉ cần chờ chủ sân chuyển khoản lại.'
              : noRefundMessage,
          style: const TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 8),
        const Text(
          'Chính sách: trên 24 giờ hoàn 100% · 12–24 giờ hoàn 50% · dưới 12 giờ không hoàn.',
          style: TextStyle(fontSize: 12, color: AppTheme.hintGrey),
        ),
      ],
    );
  }
}
