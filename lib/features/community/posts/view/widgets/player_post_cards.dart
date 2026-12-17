import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/posts/model/player_post_model.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

// Thẻ trong danh sách của tab "Tìm người chơi": bài đang tuyển và bài "Của tôi".

const List<String> _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// "T6, 05/12/2026" hoặc "Chưa rõ ngày".
String postDateLabel(DateTime? d) {
  if (d == null) return 'Chưa rõ ngày';
  final dd = d.day.toString().padLeft(2, '0');
  final mm = d.month.toString().padLeft(2, '0');
  return '${_weekdays[d.weekday - 1]}, $dd/$mm/${d.year}';
}

Widget _postThumb(String? imageUrl) {
  return CommunityThumb(
    imageUrl: imageUrl,
    fallback: Container(
      color: AppTheme.mintSoft,
      alignment: Alignment.center,
      child: const Icon(Icons.sports_tennis_rounded, size: 30, color: AppTheme.primaryColor),
    ),
  );
}

class PlayerPostCard extends StatelessWidget {
  final PlayerPost post;
  final int index;
  final VoidCallback onTap;

  const PlayerPostCard({super.key, required this.post, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final status = postStatusInfo(post.status);
    final place = post.facilityName.isNotEmpty ? '${post.facilityName} · ${post.area}' : post.area;
    final km = post.distanceKm;
    return CommunityListCard(
      index: index,
      onTap: onTap,
      leading: _postThumb(post.coverImageUrl),
      title: post.title,
      metaLines: [
        MetaLine(Icons.place_outlined, place),
        MetaLine(
          Icons.event_outlined,
          '${postDateLabel(post.date)} · ${post.startTime}–${post.endTime}',
        ),
        if (post.courtNames.trim().isNotEmpty) MetaLine(Icons.sports_tennis_outlined, post.courtNames),
      ],
      tags: [
        MiniTag(status.label, highlight: post.status == 'open'),
        MiniTag(post.levelText, icon: Icons.bar_chart_rounded),
        MiniTag('Đã có ${post.memberCount}/${post.slots} người', icon: Icons.groups_2_outlined),
        if (km != null) MiniTag('${km.toStringAsFixed(1).replaceAll('.', ',')} km', icon: Icons.near_me_outlined),
      ],
    );
  }
}

class MyPostCard extends StatelessWidget {
  final MyPostItem item;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onOpenChat;

  const MyPostCard({
    super.key,
    required this.item,
    required this.index,
    required this.onTap,
    required this.onOpenChat,
  });

  @override
  Widget build(BuildContext context) {
    final status = postStatusInfo(item.status);
    final canChat = item.roomId > 0 && item.membershipState == MembershipState.active;
    final place = item.facilityName.isNotEmpty ? '${item.facilityName} · ${item.area}' : item.area;
    return CommunityListCard(
      index: index,
      onTap: onTap,
      leading: _postThumb(item.coverImageUrl),
      title: item.title,
      metaLines: [
        MetaLine(Icons.place_outlined, place),
        MetaLine(
          Icons.event_outlined,
          item.startTime.isEmpty
              ? postDateLabel(item.date)
              : '${postDateLabel(item.date)} · ${item.startTime}–${item.endTime}',
        ),
        if (item.courtNames.trim().isNotEmpty) MetaLine(Icons.sports_tennis_outlined, item.courtNames),
      ],
      tags: [
        MiniTag(status.label, highlight: item.status == 'open'),
        MiniTag(item.role == 'owner' ? 'Bạn tạo' : 'Bạn tham gia',
            icon: Icons.person_outline_rounded, highlight: true),
        if (item.slots > 0) MiniTag('Đã có ${item.memberCount}/${item.slots} người', icon: Icons.groups_2_outlined),
      ],
      trailing: canChat
          ? IconButton(
              tooltip: 'Mở phòng chat',
              onPressed: onOpenChat,
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.mintSoft,
                foregroundColor: AppTheme.primaryColor,
              ),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
            )
          : null,
    );
  }
}
