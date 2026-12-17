import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/community/data/community_json.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/teams/model/team_model.dart';

/// API Cộng đồng — nhánh Đội nhóm (G8.9). Field và endpoint theo
/// docs/agent/features/community/api.md. Chỉ gọi mạng + đọc JSON.
class TeamsApi {
  TeamsApi._();

  static Future<CommunityPage<TeamGroup>> fetchTeams({
    String? query,
    int? levelFrom,
    int? levelTo,
    String? province,
    String? district,
    int offset = 0,
  }) async {
    final data = await ApiClient.get('/khach/doi-nhom', query: {
      if (query != null && query.trim().isNotEmpty) 'tuKhoa': query.trim(),
      if (levelFrom != null) 'trinhDoTu': levelFrom.toString(),
      if (levelTo != null) 'trinhDoDen': levelTo.toString(),
      if (province != null) 'tinhThanh': province,
      if (province != null && district != null) 'quanHuyen': district,
      'gioiHan': '$communityPageSize',
      'batDau': '$offset',
    });
    final items = communityList(data, 'doiNhom').map(TeamGroup.fromJson).toList();
    return communityPageOf(data, items, offset);
  }

  static Future<List<MyTeamItem>> fetchMyTeams() async {
    final data = await ApiClient.get('/khach/doi-nhom/cua-toi');
    return communityList(data, 'doiNhom').map(MyTeamItem.fromJson).toList();
  }

  // G8.9 — Đội nhóm
  static Future<Map<String, dynamic>> fetchTeam(int id) async =>
      communityMap(await ApiClient.get('/khach/doi-nhom/$id'));

  static Future<int> createTeam(Map<String, dynamic> body) async {
    final data = communityMap(await ApiClient.post('/khach/doi-nhom', body: body));
    return communityInt(data['maDoi']);
  }

  static Future<void> updateTeam(int id, Map<String, dynamic> body) async {
    await ApiClient.patch('/khach/doi-nhom/$id', body: body);
  }

  static Future<Map<String, dynamic>> joinTeam(int id) async =>
      communityMap(await ApiClient.post('/khach/doi-nhom/$id/tham-gia'));
  static Future<void> cancelTeamRequest(int id) async { await ApiClient.delete('/khach/doi-nhom/$id/yeu-cau-cua-toi'); }
  static Future<void> approveTeamRequest(int id, int requestId) async { await ApiClient.post('/khach/doi-nhom/$id/yeu-cau/$requestId/duyet'); }
  static Future<void> rejectTeamRequest(int id, int requestId) async { await ApiClient.post('/khach/doi-nhom/$id/yeu-cau/$requestId/tu-choi'); }
  static Future<void> leaveTeam(int id) async { await ApiClient.post('/khach/doi-nhom/$id/roi'); }
  static Future<void> removeTeamMember(int id, int userId) async { await ApiClient.delete('/khach/doi-nhom/$id/thanh-vien/$userId'); }
  static Future<void> transferTeam(int id, int userId) async { await ApiClient.post('/khach/doi-nhom/$id/chuyen-quyen', body: {'maNguoiDungMoi': userId}); }
  static Future<void> disbandTeam(int id, {String reason = 'huy_bo'}) async {
    await ApiClient.post('/khach/doi-nhom/$id/giai-tan', body: {'lyDo': reason});
  }
}
