import 'package:flutter/material.dart';

import 'package:badminton_app/core/router/notification_router.dart';
import 'package:badminton_app/features/community/chat/view/screens/community_chat_screen.dart';
import 'package:badminton_app/features/community/chat/viewmodel/chat_room_lookup.dart';
import 'package:badminton_app/features/community/posts/view/screens/player_post_detail_screen.dart';
import 'package:badminton_app/features/community/teams/view/screens/team_detail_screen.dart';

/// G18.F2: chạm thông báo cộng đồng (nhóm / bài tìm người). `team_accepted` (được duyệt vào nhóm) → mở thẳng
/// phòng chat của nhóm; không tìm thấy phòng thì mở chi tiết nhóm. Đăng ký vào `NotificationRouter` ở `main.dart`.
/// Đặt ở `features/community/view/` (cùng kiểu `complaint_notification_handler`): `core/` không được import `features/`.
Future<bool> handleCommunityNotification(BuildContext context, NotificationRoute route) async {
  final id = route.refId;
  final isTeam = route.refType == 'team';
  if (!((isTeam || route.refType == 'player_post') && id != null)) return false;
  if (route.type == 'team_accepted' && isTeam) {
    final room = await const ChatRoomLookup().findTeamRoom(id);
    if (!context.mounted) return true;
    if (room != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => CommunityChatScreen(roomId: room.roomId, title: room.title, kind: 'team', contentId: id),
      ));
      return true;
    }
  }
  if (!context.mounted) return true;
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => isTeam ? TeamDetailScreen(teamId: id) : PlayerPostDetailScreen(postId: id),
  ));
  return true;
}
