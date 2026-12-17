import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/community/data/community_json.dart';

/// API Cộng đồng — nhánh Chat (G8.10, G18.A3). Field và endpoint theo
/// docs/agent/features/community/api.md. Chỉ gọi mạng + đọc JSON (tin nhắn trả về dạng Map).
class ChatApi {
  ChatApi._();

  // G8.10 — Chat
  static Future<List<Map<String, dynamic>>> fetchMyChats() async {
    final data = await ApiClient.get('/khach/chat');
    return communityList(data, 'phongChat');
  }

  static Future<List<Map<String, dynamic>>> fetchMessages(
    int roomId, {int? beforeId, int? afterId}) async {
    final data = await ApiClient.get('/khach/chat/$roomId/tin-nhan', query: {
      if (beforeId != null) 'truocMaTin': '$beforeId',
      if (afterId != null) 'sauMaTin': '$afterId',
    });
    return communityList(data, 'tinNhan');
  }

  static Future<Map<String, dynamic>> sendMessageRest(int roomId, String content) async =>
      communityMap(await ApiClient.post('/khach/chat/$roomId/tin-nhan', body: {'noiDung': content}));

  /// G18.A3: đánh dấu đã đọc phòng chat đến [maTin] (bỏ trống = tin mới nhất). Server không bao giờ lùi.
  static Future<Map<String, dynamic>> markChatRead(int roomId, {int? maTin}) async =>
      communityMap(await ApiClient.post('/khach/chat/$roomId/da-doc', body: {
        if (maTin != null && maTin > 0) 'maTin': maTin,
      }));

  static Future<Map<String, dynamic>> fetchMembers(int roomId) async =>
      communityMap(await ApiClient.get('/khach/chat/$roomId/thanh-vien'));
}
