import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/posts/data/player_posts_api.dart';
import 'package:badminton_app/features/community/posts/model/player_post_model.dart';

/// Nguồn dữ liệu nhánh Tìm người chơi cho ViewModel (danh sách, bài của tôi, form, chi tiết, hành động).
/// Cộng đồng không lưu offline (Q14) nên chưa có cache: lớp này chỉ bọc [PlayerPostsApi] để ViewModel
/// không gọi mạng trực tiếp. Không giữ trạng thái → dùng được nhiều instance.
class PlayerPostsRepository {
  const PlayerPostsRepository();

  Future<CommunityPage<PlayerPost>> fetchPosts({
    String? query,
    int? levelFrom,
    int? levelTo,
    DateTime? date,
    String? province,
    String? district,
    Set<String>? timeSlots,
    double? latitude,
    double? longitude,
    int offset = 0,
  }) =>
      PlayerPostsApi.fetchPosts(
        query: query,
        levelFrom: levelFrom,
        levelTo: levelTo,
        date: date,
        province: province,
        district: district,
        timeSlots: timeSlots,
        latitude: latitude,
        longitude: longitude,
        offset: offset,
      );

  Future<List<MyPostItem>> fetchMyPosts() => PlayerPostsApi.fetchMyPosts();

  Future<List<LinkableBooking>> fetchLinkableBookings() => PlayerPostsApi.fetchLinkableBookings();

  Future<List<CommunityCourt>> fetchFacilityCourts(int facilityId) =>
      PlayerPostsApi.fetchFacilityCourts(facilityId);

  Future<List<CommunityFacility>> searchFacilities({String? query, double? latitude, double? longitude}) =>
      PlayerPostsApi.searchFacilities(query: query, latitude: latitude, longitude: longitude);

  Future<Map<String, dynamic>> fetchPost(int id) => PlayerPostsApi.fetchPost(id);

  Future<int> createPost(Map<String, dynamic> body) => PlayerPostsApi.createPost(body);

  Future<void> updatePost(int id, Map<String, dynamic> body) => PlayerPostsApi.updatePost(id, body);

  Future<void> joinPost(int id) => PlayerPostsApi.joinPost(id);

  Future<void> leavePost(int id) => PlayerPostsApi.leavePost(id);

  Future<void> closePost(int id) => PlayerPostsApi.closePost(id);

  Future<void> reopenPost(int id) => PlayerPostsApi.reopenPost(id);

  Future<void> cancelPost(int id, {String reason = 'huy_bo'}) => PlayerPostsApi.cancelPost(id, reason: reason);

  Future<void> removePostMember(int id, int userId) => PlayerPostsApi.removePostMember(id, userId);
}
