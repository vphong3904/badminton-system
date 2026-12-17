import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/chat/model/chat_message_model.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

// Các khối hiển thị tin nhắn của màn Phòng chat (tách từ community_chat_screen, R11.3). Chỉ nhận dữ liệu.

/// Dấu ngày giữa các tin ("Hôm nay", "Hôm qua", dd/MM/yyyy).
class ChatDaySeparator extends StatelessWidget {
  final DateTime day;

  const ChatDaySeparator({super.key, required this.day});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: kCardShadow,
          ),
          child: Text(
            chatDayLabel(day),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.hintGrey,
            ),
          ),
        ),
      ),
    );
  }
}

/// Một tin nhắn trong danh sách: bong bóng (của mình / người khác, theo cụm), tên + ảnh người gửi, giờ, hiệu ứng
/// xuất hiện cho tin đến sau khi mở màn.
class ChatMessageRow extends StatelessWidget {
  final ChatRow row;
  final int? myId;
  final int animateAfterId;

  const ChatMessageRow({super.key, required this.row, required this.myId, required this.animateAfterId});

  @override
  Widget build(BuildContext context) {
    final m = row.msg!;
    final mine = communityInt(m['maNguoiGui']) == myId;
    final pending = m['dangGui'] == true;
    final name = communityStr(m['tenNguoiGui']);
    final time = chatClock(parseChatTime(m['ngayTao']));
    final isNew = pending || communityInt(m['maTin']) > animateAfterId;

    const big = Radius.circular(18);
    const small = Radius.circular(5);
    const tail = Radius.circular(4);
    final radius = mine
        ? BorderRadius.only(
            topLeft: big,
            bottomLeft: big,
            topRight: row.first ? big : small,
            bottomRight: row.last ? tail : small,
          )
        : BorderRadius.only(
            topRight: big,
            bottomRight: big,
            topLeft: row.first ? big : small,
            bottomLeft: row.last ? tail : small,
          );

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.72),
      padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
      decoration: BoxDecoration(
        color: mine
            ? (pending
                ? AppTheme.primaryColor.withValues(alpha: 0.7)
                : AppTheme.primaryColor)
            : Colors.white,
        borderRadius: radius,
        boxShadow: mine ? null : kCardShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            communityStr(m['noiDung']),
            style: TextStyle(
              fontSize: 15,
              height: 1.32,
              color: mine ? Colors.white : AppTheme.ink,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pending) ...[
                const Icon(Icons.schedule_rounded, size: 11, color: Colors.white70),
                const SizedBox(width: 3),
              ],
              Text(
                time,
                style: TextStyle(
                  fontSize: 10.5,
                  color: mine ? Colors.white70 : AppTheme.hintGrey,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final content = Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (!mine && row.first && name.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 3),
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryColor,
              ),
            ),
          ),
        bubble,
      ],
    );

    final line = Padding(
      padding: EdgeInsets.only(top: row.first ? 8 : 2),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            SizedBox(
              width: 30,
              child: row.last
                  ? CommunityAvatar(
                      name: name,
                      imageUrl: avatarUrlOf(m),
                      radius: 14,
                    )
                  : null,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(child: content),
        ],
      ),
    );

    if (!isNew) return line;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 10 * (1 - value)), child: child),
      ),
      child: line,
    );
  }
}
