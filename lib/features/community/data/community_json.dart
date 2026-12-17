import 'package:badminton_app/features/community/model/community_common_model.dart';

/// Hàm đọc JSON/phân trang dùng chung cho các `*_api.dart` của Cộng đồng (chỉ đọc dữ liệu, không gọi mạng).

/// Số bài mỗi lần tải (đủ cho khoảng 3 thẻ một màn hình + dư để cuộn mượt).
const int communityPageSize = 10;

String communityYmd(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

List<Map<String, dynamic>> communityList(dynamic data, String key) {
  if (data is! Map) return const <Map<String, dynamic>>[];
  final map = data.cast<String, dynamic>();
  return (map[key] as List? ?? const <dynamic>[])
      .whereType<Map>()
      .map((item) => item.cast<String, dynamic>())
      .toList();
}

Map<String, dynamic> communityMap(dynamic data) =>
    data is Map ? data.cast<String, dynamic>() : <String, dynamic>{};

CommunityPage<T> communityPageOf<T>(dynamic data, List<T> items, int offset) {
  final map = data is Map ? data.cast<String, dynamic>() : const <String, dynamic>{};
  return CommunityPage<T>(
    items: items,
    hasMore: map['coTiepTheo'] == true,
    nextOffset: communityInt(map['batDauTiep']) > 0 ? communityInt(map['batDauTiep']) : offset + items.length,
  );
}
