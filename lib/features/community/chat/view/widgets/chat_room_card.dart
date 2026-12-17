import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/chat/model/chat_message_model.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/unread_badge.dart';

/// Thẻ một phòng trong màn "Trò chuyện": tên, tin cuối, giờ, loại, số thành viên, badge chưa đọc.
class ChatRoomCard extends StatelessWidget {
  final Map<String, dynamic> room;
  final int index;
  final VoidCallback onTap;

  const ChatRoomCard({super.key, required this.room, required this.index, required this.onTap});

  String _subtitle(Map<String, dynamic> room) {
    final last = communityStr(room['tinNhanCuoi']).trim();
    if (last.isNotEmpty) return last;
    return 'Chưa có tin nhắn';
  }

  @override
  Widget build(BuildContext context) {
    final isTeam = communityStr(room['loaiNoiDung']) == 'team';
    final title = communityStr(room['tieuDe']).isEmpty
        ? 'Cuộc trò chuyện'
        : communityStr(room['tieuDe']);
    final count = communityInt(room['soThanhVien']);
    final time = chatRoomTimeLabel(room);
    final unread = communityInt(room['soTinChuaDoc']);
    final hasUnread = unread > 0;
    return FadeSlideIn(
      index: index,
      child: CommunityCard(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppTheme.mintSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                isTeam ? Icons.groups_outlined : Icons.sports_tennis_outlined,
                color: AppTheme.primaryColor,
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: hasUnread ? FontWeight.w900 : FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                      ),
                      if (time != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          time,
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.hintGrey),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _subtitle(room),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: hasUnread ? AppTheme.ink : AppTheme.hintGrey,
                      fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      MiniTag(
                        isTeam ? 'Đội nhóm' : 'Tìm đồng đội',
                        icon: isTeam ? Icons.groups_outlined : Icons.sports_tennis_outlined,
                        highlight: true,
                      ),
                      const SizedBox(width: 6),
                      MiniTag('$count', icon: Icons.people_outline_rounded),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (hasUnread) ...[UnreadBadge(unread), const SizedBox(width: 2)],
            const Icon(Icons.chevron_right_rounded, color: AppTheme.hintGrey),
          ],
        ),
      ),
    );
  }
}
