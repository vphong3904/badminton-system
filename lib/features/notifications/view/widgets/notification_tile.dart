import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/notifications/model/notification_model.dart';
import 'package:badminton_app/features/notifications/view/widgets/notification_style.dart';

String _timeAgo(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'Vừa xong';
  if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
  if (diff.inHours < 24) return '${diff.inHours} giờ trước';
  if (diff.inDays < 7) return '${diff.inDays} ngày trước';
  final d = time.day.toString().padLeft(2, '0');
  final m = time.month.toString().padLeft(2, '0');
  return '$d/$m/${time.year}';
}

/// Một dòng thông báo. Nút "Đồng ý / Từ chối chuyển sân" hiện khi [showMoveActions] (G9.M3).
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.notification,
    required this.onTap,
    this.showMoveActions = false,
    this.rejectingId,
    this.onAcceptMove,
    this.onRejectMove,
  });

  final AppNotification notification;
  final VoidCallback onTap;
  final bool showMoveActions;
  final int? rejectingId; // mã đơn đang gửi yêu cầu (null = rảnh)
  final VoidCallback? onAcceptMove;
  final VoidCallback? onRejectMove;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final style = notificationStyleOf(n.type);
    final busy = rejectingId != null;
    return ListTile(
      tileColor: n.read ? null : AppTheme.mintSoft.withValues(alpha: 0.45),
      leading: CircleAvatar(
        backgroundColor: style.color.withValues(alpha: 0.14),
        child: Icon(style.icon, color: style.color),
      ),
      title: Text(
        n.title,
        style: TextStyle(fontWeight: n.read ? FontWeight.w500 : FontWeight.bold),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n.message),
            const SizedBox(height: 4),
            Text(
              _timeAgo(n.createdAt),
              style: const TextStyle(fontSize: 12, color: AppTheme.hintGrey),
            ),
            if (showMoveActions) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: busy ? null : onAcceptMove,
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Đồng ý chuyển sân'),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: busy ? null : onRejectMove,
                style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                icon: rejectingId == n.refId
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.undo_rounded, size: 18),
                label: const Text('Từ chối chuyển sân'),
              ),
            ],
          ],
        ),
      ),
      isThreeLine: true,
      trailing: n.read ? null : const CircleAvatar(radius: 4, backgroundColor: AppTheme.primaryColor),
      onTap: onTap,
    );
  }
}
