import 'package:badminton_app/core/network/api_client.dart' show ApiClient;
import 'package:badminton_app/features/community/data/community_api.dart';

/// Nguồn dữ liệu dùng chung các nhánh Cộng đồng cho ViewModel: tải ảnh bìa / ảnh đại diện, báo cáo nội dung, kiểm
/// đã đăng nhập chưa. Chỉ bọc [CommunityApi] để View / ViewModel không gọi mạng trực tiếp. Không giữ trạng thái.
class CommunityRepository {
  const CommunityRepository();

  /// Có token đăng nhập hay chưa (khách chưa đăng nhập vẫn xem được Đội nhóm).
  bool get hasToken => ApiClient.hasToken;

  Future<String> uploadImage({required List<int> bytes, required String filename}) =>
      CommunityApi.uploadImage(bytes: bytes, filename: filename);

  Future<void> report({required String type, required int targetId, required String reason, String? note}) =>
      CommunityApi.report(type: type, targetId: targetId, reason: reason, note: note);
}
