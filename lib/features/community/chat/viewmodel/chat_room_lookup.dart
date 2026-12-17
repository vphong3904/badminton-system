import 'package:badminton_app/features/community/chat/data/chat_repository.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';

/// Phòng chat tìm được: mã phòng + tiêu đề hiện trên màn chat.
class ChatRoomRef {
  final int roomId;
  final String title;

  const ChatRoomRef({required this.roomId, required this.title});
}

/// Tra phòng chat của một nội dung cộng đồng (R11.4: thay cho việc handler thông báo gọi `ChatApi` trực tiếp).
class ChatRoomLookup {
  const ChatRoomLookup({ChatRepository repository = const ChatRepository()}) : _repo = repository;

  final ChatRepository _repo;

  /// Phòng chat của nhóm [teamId] trong danh sách phòng của tôi; không có / lỗi tải → null (người gọi rơi về chi tiết nhóm).
  Future<ChatRoomRef?> findTeamRoom(int teamId) async {
    try {
      final rooms = await _repo.fetchMyChats();
      for (final r in rooms) {
        if (communityStr(r['loaiNoiDung']) == 'team' && communityInt(r['maNoiDung'], fallback: -1) == teamId) {
          final title = communityStr(r['tieuDe']);
          return ChatRoomRef(roomId: communityInt(r['maPhong']), title: title.isEmpty ? 'Cuộc trò chuyện' : title);
        }
      }
    } catch (_) {
      // Lỗi tải phòng: người gọi rơi về chi tiết nhóm.
    }
    return null;
  }
}
