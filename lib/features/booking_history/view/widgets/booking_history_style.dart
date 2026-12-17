import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';

// TRẠNG THÁI LỊCH ĐẶT (mã `trangThaiHienThi` do backend trả)
// Xanh: thành công / đã hoàn tiền · Cam: đang chờ · Đỏ: bị từ chối, huỷ, hết hạn · Xám: chưa thanh toán.

Color historyStatusColor(String displayStatus) {
  switch (displayStatus) {
    case 'paid':
    case 'checked_in':
    case 'completed':
    case 'cancelled_refunded':
    case 'cancelled_refund_received':
    case 'late_payment_refunded':
      return AppTheme.primaryColor;

    case 'awaiting_owner_approval':
    case 'cancelled_refund_pending':
    case 'late_payment_refund_pending':
      return Colors.orange;

    case 'payment_rejected':
    case 'cancelled_refund_failed':
    case 'cancelled_no_refund':
    case 'cancelled_unpaid':
    case 'cancelled_owner_rejected': // G11.F2: chủ sân từ chối thanh toán
    case 'cancelled_by_owner': // G11.F2: chủ sân hủy
    case 'cancelled_admin_rejected': // G11.A4: Admin từ chối thanh toán
    case 'auto_cancelled_overdue': // G11.J: tự động hủy do quá hạn duyệt
    case 'auto_cancelled_refund_declined': // G11.J14: tự hủy + chủ sân từ chối hoàn tiền
    case 'expired':
      return AppTheme.danger;

    default: // awaiting_payment, unknown
      return AppTheme.hintGrey;
  }
}

// TRẠNG THÁI THANH TOÁN

Color historyPaymentColor(String status) {
  switch (status) {
    case 'Đã thanh toán':
      return AppTheme.primaryColor;

    case 'Chờ xác nhận':
      return Colors.orange;

    case 'Thanh toán thất bại':
      return AppTheme.danger;

    case 'Thanh toán tại sân':
      return AppTheme.primaryColor;

    default:
      return AppTheme.hintGrey;
  }
}

// THẺ TRẠNG THÁI

/// Chip trạng thái nhỏ (trạng thái đơn, thanh toán, đã đánh giá, đã khiếu nại).
class HistoryStatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const HistoryStatusChip(this.label, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Một dòng "nhãn — giá trị" của thẻ đơn / chi tiết đơn.
class HistoryInfoRow extends StatelessWidget {
  final String label;
  final String value;

  const HistoryInfoRow(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54, fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

String formatHistoryDateTime(DateTime date) {
  final value = date.toLocal();

  return '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/'
      '${value.year} '
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';
}

String formatHistoryDate(DateTime date) {
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.year}';
}
