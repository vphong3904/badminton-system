import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/community/data/community_json.dart';

/// API Cộng đồng dùng chung các nhánh (tải ảnh bìa/ảnh đại diện, báo cáo bài/nhóm). Field và endpoint theo
/// docs/agent/features/community/api.md. Nhánh riêng: `posts/data/player_posts_api.dart`,
/// `teams/data/teams_api.dart`, `chat/data/chat_api.dart`.
class CommunityApi {
  CommunityApi._();

  /// Tải ảnh bìa/ảnh đại diện lên server (gọi lúc bấm Lưu). Trả đường dẫn tương đối để gửi kèm.
  static Future<String> uploadImage({
    required List<int> bytes,
    required String filename,
  }) async {
    final data = communityMap(await ApiClient.postFileBytes(
      '/khach/cong-dong/anh',
      field: 'tepAnh',
      bytes: bytes,
      filename: filename,
    ));
    return '${data['duongDan'] ?? ''}';
  }

  // Báo cáo bài/nhóm (dùng chung hộp báo cáo)
  static Future<void> report({
    required String type,
    required int targetId,
    required String reason,
    String? note,
  }) async {
    await ApiClient.post('/khach/bao-cao', body: {
      'loaiDoiTuong': type,
      'maDoiTuong': targetId,
      'lyDo': reason,
      if (note != null && note.trim().isNotEmpty) 'noiDung': note.trim(),
    });
  }
}
