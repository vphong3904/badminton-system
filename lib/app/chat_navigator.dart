import 'package:flutter/material.dart';

import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/features/community/chat/data/chat_api.dart';
import 'package:badminton_app/features/community/chat/view/screens/community_chat_list_screen.dart';
import 'package:badminton_app/features/community/chat/view/screens/community_chat_screen.dart';

/// Mở danh sách chat / một phòng chat từ nơi ngoài feature community (banner tin mới, thông báo).
class ChatNavigator {
  ChatNavigator({required this.contextOf, required this.ensureLoggedIn});

  final BuildContext? Function() contextOf;
  final Future<bool> Function() ensureLoggedIn;

  Future<void> openList() async {
    if (!await ensureLoggedIn()) return;
    final context = contextOf();
    if (context == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => const CommunityChatListScreen()),
    );
  }

  /// Mở thẳng phòng chat [roomId] (tra tiêu đề/loại trong danh sách phòng của tôi); không thấy thì mở danh sách chat.
  Future<void> openRoom(int roomId) async {
    if (!CurrentSession.isLoggedIn) return;
    Map<String, dynamic>? room;
    try {
      final rooms = await ChatApi.fetchMyChats();
      for (final r in rooms) {
        final id = r['maPhong'];
        if ((id is num ? id.toInt() : int.tryParse('$id')) == roomId) {
          room = r;
          break;
        }
      }
    } catch (_) {
      // Lỗi tải: rơi về danh sách chat.
    }
    final context = contextOf();
    if (context == null) return;
    if (room == null) {
      await openList();
      return;
    }
    final kind = '${room['loaiNoiDung'] ?? ''}'.isEmpty ? 'player_post' : '${room['loaiNoiDung']}';
    final title = '${room['tieuDe'] ?? ''}'.isEmpty ? 'Cuộc trò chuyện' : '${room['tieuDe']}';
    final contentRaw = room['maNoiDung'];
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CommunityChatScreen(
          roomId: roomId,
          title: title,
          kind: kind,
          contentId: contentRaw is num ? contentRaw.toInt() : int.tryParse('$contentRaw') ?? 0,
        ),
      ),
    );
  }
}
