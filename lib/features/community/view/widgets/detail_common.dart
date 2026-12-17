import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show ApiException, NetworkErrorKind;
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart' show communityFileUrl;
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/report_sheet.dart';

// Thành phần dùng chung cho các màn chi tiết / form của Cộng đồng (tách từ community_detail_screens, R11.1):
// hàm đọc/định dạng, menu, toast lỗi, báo cáo nội dung, phần đầu màn, dòng thành viên, khung lỗi.
String textOf(dynamic v) => (v ?? '').toString();
String timeText(dynamic value) {
  final time = textOf(value).trim();
  // API đôi khi trả về giờ rỗng/null hoặc không đủ định dạng HH:mm:ss.
  return time.length >= 5 ? time.substring(0, 5) : (time.isEmpty ? '--:--' : time);
}

int intOf(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String dateText(dynamic raw) {
  final text = textOf(raw);
  if (text.length < 10) return 'Chưa chọn ngày';
  final d = DateTime.tryParse(text.substring(0, 10));
  if (d == null) return text;
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

/// "YYYY-MM-DD HH:mm:ss" → "HH:mm dd/MM/yyyy" (hạn tuyển của bài, G11.H4).
String dateTimeText(dynamic raw) {
  final text = textOf(raw).trim();
  if (text.length < 16) return '';
  return '${text.substring(11, 16)} ${dateText(text)}';
}

String? avatarUrlOf(Map<String, dynamic> m, [String key = 'anhDaiDien']) {
  final raw = textOf(m[key]);
  return communityFileUrl(raw);
}

PopupMenuItem<String> detailMenuItem(
  String value,
  IconData icon,
  String label, {
  bool danger = false,
}) {
  final color = danger ? AppTheme.danger : AppTheme.ink;
  return PopupMenuItem<String>(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 19, color: danger ? AppTheme.danger : AppTheme.primaryColor),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

/// Lỗi của nút hành động (G11.I12): lỗi kết nối → thẻ + banner đỏ đáy (Thử lại nếu có [onRetry]);
/// lỗi nghiệp vụ → toast như cũ.
void showApiToast(BuildContext context, ApiException e, {VoidCallback? onRetry, MessageKind kind = MessageKind.danger}) {
  if (!context.mounted) return;
  if (e.isConnectionError) {
    handleNetworkError(context, e, onRetry: onRetry);
  } else {
    showAppToast(context, e.message, kind: kind);
  }
}

/// Gửi báo cáo của một nội dung (ViewModel của màn chi tiết cung cấp, vd `TeamDetailViewModel.submitReport`);
/// lỗi thì ném `ApiException`.
typedef ReportSubmit = Future<void> Function(String reason, String? note);

/// Báo cáo nội dung vi phạm (G11.H1). Trả về true nếu đã gửi (hoặc đã từng báo cáo).
/// Lý do gửi bằng MÃ (`inappropriate`, `misleading`, `spam`, `harassment`, `fraud`, `other`).
Future<bool> reportContent(BuildContext context, ReportSubmit submit) async {
  final input = await showReportSheet(context);
  if (input == null || !context.mounted) return false;
  try {
    await submit(input.reason, input.note);
    if (context.mounted) {
      showAppToast(
        context,
        'Đã gửi báo cáo. Cảm ơn bạn đã phản hồi.',
        kind: MessageKind.success,
      );
    }
    return true;
  } on ApiException catch (e) {
    // Lỗi kết nối: Thử lại gửi lại đúng lý do/ghi chú vừa nhập.
    showApiToast(context, e, onRetry: () => reportContent(context, submit));
    return e.code == 'REPORT_ALREADY_EXISTS';
  }
}

// ---------------------------------------------------------------------------
// Thành phần dùng chung cho màn chi tiết
// ---------------------------------------------------------------------------

/// Phần đầu màn chi tiết: nền xanh bo đáy, tiếp nối AppBar xanh.
class DetailHero extends StatelessWidget {
  final Widget? leading;
  final String title;
  final List<Widget> chips;
  final Widget? footer;

  const DetailHero({
    this.leading,
    required this.title,
    required this.chips,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
      decoration: const BoxDecoration(
        color: AppTheme.primaryColor,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: chips),
                if (footer != null) ...[const SizedBox(height: 12), footer!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class HeroChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const HeroChip(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dòng một thành viên: avatar + tên + vai trò (+ nút thao tác bên phải).
class MemberRow extends StatelessWidget {
  final Map<String, dynamic> member;
  final String ownerLabel;
  final bool isMe;
  final Widget? trailing;

  const MemberRow({
    required this.member,
    required this.ownerLabel,
    required this.isMe,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isOwner = textOf(member['vaiTro']) == 'owner';
    final name = textOf(member['hoTen']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          CommunityAvatar(name: name, imageUrl: avatarUrlOf(member), radius: 21),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      const MiniTag('Bạn', highlight: true),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (isOwner)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.workspace_premium_rounded,
                          size: 14,
                          color: AppTheme.warning,
                        ),
                      ),
                    Text(
                      isOwner ? ownerLabel : 'Thành viên',
                      style: const TextStyle(fontSize: 12, color: AppTheme.hintGrey),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Màn chi tiết lỗi kết nối ở lần tải đầu: thẻ chuẩn + banner đỏ đáy (Thử lại chỉ với lỗi máy chủ, Q15).
Widget detailScaffoldNetwork({
  required String title,
  required NetworkErrorKind kind,
  required Future<void> Function() onRetry,
}) {
  return Scaffold(
    backgroundColor: AppTheme.backgroundColor,
    appBar: communityAppBar(title: Text(title)),
    body: NetworkErrorFrame(
      kind: kind,
      child: NetworkErrorScroll(kind: kind, onRefresh: onRetry),
    ),
  );
}

Widget detailScaffoldMessage(
  BuildContext context, {
  required String title,
  required String? message,
}) {
  return Scaffold(
    backgroundColor: AppTheme.backgroundColor,
    appBar: communityAppBar(title: Text(title)),
    body: CommunityStateView(
      icon: Icons.visibility_off_outlined,
      title: 'Không xem được nội dung',
      message: message ?? 'Không tải được nội dung.',
      actionLabel: 'Quay lại',
      onAction: () => Navigator.pop(context),
    ),
  );
}
