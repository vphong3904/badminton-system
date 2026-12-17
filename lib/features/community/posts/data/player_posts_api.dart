import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/community/data/community_json.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/posts/model/player_post_model.dart';

/// API Cộng đồng — nhánh Tìm người chơi (G8.8, G13). Field và endpoint theo
/// docs/agent/features/community/api.md. Chỉ gọi mạng + đọc JSON.
class PlayerPostsApi {
  PlayerPostsApi._();

  /// Danh sách bài (phân trang). Có [latitude]/[longitude] thì server xếp gần nhà trước
  /// (theo vị trí cơ sở của bài); không có thì xếp theo ngày đăng mới → cũ.
  static Future<CommunityPage<PlayerPost>> fetchPosts({
    String? query,
    int? levelFrom,
    int? levelTo,
    DateTime? date,
    String? province,
    String? district,
    /// Khung giờ chơi: 'sang' (<12h), 'chieu' (12–17h), 'toi' (từ 17h); chọn nhiều = hoặc.
    Set<String>? timeSlots,
    double? latitude,
    double? longitude,
    int offset = 0,
  }) async {
    final data = await ApiClient.get('/khach/tim-nguoi', query: {
      if (query != null && query.trim().isNotEmpty) 'tuKhoa': query.trim(),
      if (levelFrom != null) 'trinhDoTu': levelFrom.toString(),
      if (levelTo != null) 'trinhDoDen': levelTo.toString(),
      if (date != null) 'ngay': communityYmd(date),
      if (province != null) 'tinhThanh': province,
      if (province != null && district != null) 'quanHuyen': district,
      if (timeSlots != null && timeSlots.isNotEmpty) 'khungGio': timeSlots.join(','),
      if (latitude != null && longitude != null) ...{
        'viDo': latitude.toString(),
        'kinhDo': longitude.toString(),
      },
      'gioiHan': '$communityPageSize',
      'batDau': '$offset',
    });
    final items = communityList(data, 'baiTimNguoi').map(PlayerPost.fromJson).toList();
    return communityPageOf(data, items, offset);
  }

  static Future<List<MyPostItem>> fetchMyPosts() async {
    final data = await ApiClient.get('/khach/tim-nguoi/cua-toi');
    return communityList(data, 'baiTimNguoi').map(MyPostItem.fromJson).toList();
  }

  // G13 — dữ liệu cho form tạo bài
  static Future<List<LinkableBooking>> fetchLinkableBookings() async {
    final data = await ApiClient.get('/khach/cong-dong/don-dat-san');
    return communityList(data, 'donDatSan').map(LinkableBooking.fromJson).toList();
  }

  static Future<List<CommunityFacility>> searchFacilities({
    String? query,
    double? latitude,
    double? longitude,
  }) async {
    final data = await ApiClient.get('/khach/cong-dong/co-so', query: {
      if (query != null && query.trim().isNotEmpty) 'tuKhoa': query.trim(),
      if (latitude != null && longitude != null) ...{
        'viDo': latitude.toString(),
        'kinhDo': longitude.toString(),
      },
    });
    return communityList(data, 'coSo').map(CommunityFacility.fromJson).toList();
  }

  static Future<List<CommunityCourt>> fetchFacilityCourts(int facilityId) async {
    final data = await ApiClient.get('/khach/cong-dong/co-so/$facilityId/san');
    return communityList(data, 'san').map(CommunityCourt.fromJson).toList();
  }

  // G8.8 — Bài tìm người chơi
  static Future<Map<String, dynamic>> fetchPost(int id) async =>
      communityMap(await ApiClient.get('/khach/tim-nguoi/$id'));

  static Future<int> createPost(Map<String, dynamic> body) async {
    final data = communityMap(await ApiClient.post('/khach/tim-nguoi', body: body));
    return communityInt(data['maBai']);
  }

  static Future<void> updatePost(int id, Map<String, dynamic> body) async {
    await ApiClient.patch('/khach/tim-nguoi/$id', body: body);
  }

  static Future<void> joinPost(int id) async { await ApiClient.post('/khach/tim-nguoi/$id/tham-gia'); }
  static Future<void> leavePost(int id) async { await ApiClient.post('/khach/tim-nguoi/$id/roi'); }
  static Future<void> closePost(int id) async { await ApiClient.post('/khach/tim-nguoi/$id/dong-tuyen'); }
  static Future<void> reopenPost(int id) async { await ApiClient.post('/khach/tim-nguoi/$id/mo-tuyen'); }
  /// [reason]: 'du_nguoi' (xóa vì đủ người) hoặc 'huy_bo' (xóa vì hủy bỏ).
  static Future<void> cancelPost(int id, {String reason = 'huy_bo'}) async {
    await ApiClient.post('/khach/tim-nguoi/$id/huy', body: {'lyDo': reason});
  }
  static Future<void> removePostMember(int id, int userId) async { await ApiClient.delete('/khach/tim-nguoi/$id/thanh-vien/$userId'); }
}
