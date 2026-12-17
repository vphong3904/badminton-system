import 'package:badminton_app/core/network/api_client.dart' show ApiClient;
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/teams/data/teams_api.dart';
import 'package:badminton_app/features/community/teams/model/team_model.dart';

/// Nguồn dữ liệu nhánh Đội nhóm cho ViewModel (danh sách, của tôi, form, chi tiết, hành động).
/// Cộng đồng không lưu offline (Q14) nên chưa có cache: lớp này chỉ bọc [TeamsApi] để ViewModel không gọi mạng
/// trực tiếp. Không giữ trạng thái → dùng được nhiều instance.
class TeamsRepository {
  const TeamsRepository();

  /// Đã có phiên đăng nhập (token). Danh sách nhóm công khai, chỉ "Của tôi" và hành động mới cần.
  bool get hasToken => ApiClient.hasToken;

  Future<CommunityPage<TeamGroup>> fetchTeams({
    String? query,
    int? levelFrom,
    int? levelTo,
    String? province,
    String? district,
    int offset = 0,
  }) =>
      TeamsApi.fetchTeams(
        query: query,
        levelFrom: levelFrom,
        levelTo: levelTo,
        province: province,
        district: district,
        offset: offset,
      );

  Future<List<MyTeamItem>> fetchMyTeams() => TeamsApi.fetchMyTeams();

  Future<Map<String, dynamic>> fetchTeam(int id) => TeamsApi.fetchTeam(id);

  Future<int> createTeam(Map<String, dynamic> body) => TeamsApi.createTeam(body);

  Future<void> updateTeam(int id, Map<String, dynamic> body) => TeamsApi.updateTeam(id, body);

  Future<Map<String, dynamic>> joinTeam(int id) => TeamsApi.joinTeam(id);

  Future<void> cancelTeamRequest(int id) => TeamsApi.cancelTeamRequest(id);

  Future<void> approveTeamRequest(int id, int requestId) => TeamsApi.approveTeamRequest(id, requestId);

  Future<void> rejectTeamRequest(int id, int requestId) => TeamsApi.rejectTeamRequest(id, requestId);

  Future<void> leaveTeam(int id) => TeamsApi.leaveTeam(id);

  Future<void> removeTeamMember(int id, int userId) => TeamsApi.removeTeamMember(id, userId);

  Future<void> transferTeam(int id, int userId) => TeamsApi.transferTeam(id, userId);

  Future<void> disbandTeam(int id, {String reason = 'huy_bo'}) => TeamsApi.disbandTeam(id, reason: reason);
}
