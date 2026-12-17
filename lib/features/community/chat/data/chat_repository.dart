import 'package:badminton_app/features/community/chat/data/chat_api.dart';
import 'package:badminton_app/features/community/posts/data/player_posts_repository.dart';
import 'package:badminton_app/features/community/teams/data/teams_repository.dart';

/// Nguồn dữ liệu nhánh Chat cho ViewModel: phòng chat, tin nhắn, thành viên, và các hành động quản lý phòng
/// (xóa thành viên / chuyển quyền / giải tán) đi qua repository của nhánh Đội nhóm và Tìm người chơi.
/// Socket vẫn do ViewModel nghe trực tiếp ([SocketService]). Không giữ trạng thái.
class ChatRepository {
  const ChatRepository({
    TeamsRepository teams = const TeamsRepository(),
    PlayerPostsRepository posts = const PlayerPostsRepository(),
  })  : _teams = teams,
        _posts = posts;

  final TeamsRepository _teams;
  final PlayerPostsRepository _posts;

  Future<List<Map<String, dynamic>>> fetchMyChats() => ChatApi.fetchMyChats();

  Future<List<Map<String, dynamic>>> fetchMessages(int roomId, {int? beforeId, int? afterId}) =>
      ChatApi.fetchMessages(roomId, beforeId: beforeId, afterId: afterId);

  Future<Map<String, dynamic>> sendMessageRest(int roomId, String content) =>
      ChatApi.sendMessageRest(roomId, content);

  Future<Map<String, dynamic>> markChatRead(int roomId, {int? maTin}) => ChatApi.markChatRead(roomId, maTin: maTin);

  Future<Map<String, dynamic>> fetchMembers(int roomId) => ChatApi.fetchMembers(roomId);

  Future<void> transferTeam(int teamId, int userId) => _teams.transferTeam(teamId, userId);

  Future<void> removeTeamMember(int teamId, int userId) => _teams.removeTeamMember(teamId, userId);

  Future<void> disbandTeam(int teamId) => _teams.disbandTeam(teamId);

  Future<void> removePostMember(int postId, int userId) => _posts.removePostMember(postId, userId);

  Future<void> cancelPost(int postId) => _posts.cancelPost(postId);
}
