import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';

/// Biểu tượng + màu của từng loại thông báo (`loai`).
({IconData icon, Color color}) notificationStyleOf(String type) {
  switch (type) {
    case 'booking_created':
      return (icon: Icons.event_available, color: AppTheme.primaryColor);
    case 'payment_success':
      return (icon: Icons.check_circle, color: AppTheme.primaryColor);
    case 'payment_failed':
      return (icon: Icons.error_outline, color: AppTheme.danger);
    case 'booking_cancelled':
      return (icon: Icons.event_busy, color: AppTheme.danger);
    case 'payment_auto_cancelled': // G11.J9: chủ sân không duyệt kịp, đơn tự hủy + hoàn 100%
      return (icon: Icons.timer_off_outlined, color: AppTheme.danger);
    case 'refund_declined': // G11.J14: chủ sân từ chối hoàn tiền đơn tự hủy
      return (icon: Icons.report_problem_outlined, color: AppTheme.danger);
    case 'refund_requested':
      return (icon: Icons.currency_exchange, color: Colors.orange);
    case 'refund_completed':
    case 'refund':
      return (icon: Icons.payments_outlined, color: AppTheme.primaryColor);
    case 'hold_expiring':
      return (icon: Icons.timer_outlined, color: AppTheme.warning);
    case 'confirm_expiring':
      return (icon: Icons.hourglass_bottom_rounded, color: AppTheme.warning);
    case 'booking_moved':
      return (icon: Icons.swap_horiz_rounded, color: AppTheme.warning);
    case 'refund_expiring':
      return (icon: Icons.alarm_rounded, color: AppTheme.warning);
    case 'payment_auto_confirmed':
      return (icon: Icons.verified_rounded, color: AppTheme.primaryColor);
    case 'checkin_success':
      return (icon: Icons.qr_code_scanner_rounded, color: AppTheme.primaryColor);
    case 'refund_reminder':
      return (icon: Icons.notifications_active_outlined, color: AppTheme.warning);
    case 'refund_escalated':
      return (icon: Icons.priority_high_rounded, color: AppTheme.danger);
    case 'refund_received':
      return (icon: Icons.task_alt_rounded, color: AppTheme.primaryColor);
    case 'refund_not_received':
      return (icon: Icons.report_problem_outlined, color: AppTheme.danger);
    case 'complaint_received':
    case 'complaint_resolved':
      return (icon: Icons.report_gmailerrorred, color: Colors.orange);
    case 'owner_warning':
    case 'owner_banned':
      return (icon: Icons.warning_amber_rounded, color: AppTheme.danger);
    case 'review_sent':
      return (icon: Icons.star_rounded, color: AppTheme.primaryColor);
    case 'review_received':
      return (icon: Icons.star_half_rounded, color: Colors.amber.shade700);
    case 'review_replied':
      return (icon: Icons.reply_rounded, color: AppTheme.primaryColor);
    case 'review_hidden':
      return (icon: Icons.visibility_off_outlined, color: AppTheme.danger);
    case 'review_reminder':
      return (icon: Icons.rate_review_outlined, color: Colors.orange);
    // G18.F2: cộng đồng — có người vào nhóm / xin vào nhóm / được duyệt / bị từ chối.
    case 'post_joined':
      return (icon: Icons.group_add_rounded, color: AppTheme.primaryColor);
    case 'team_request':
      return (icon: Icons.how_to_reg_outlined, color: AppTheme.warning);
    case 'team_accepted':
      return (icon: Icons.groups_rounded, color: AppTheme.primaryColor);
    case 'team_rejected':
      return (icon: Icons.person_off_outlined, color: AppTheme.danger);
    default:
      return (icon: Icons.notifications_outlined, color: AppTheme.hintGrey);
  }
}
