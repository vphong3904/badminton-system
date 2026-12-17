import 'package:badminton_app/core/network/api_client.dart' show ApiClient;

/// Phần model dùng chung của Cộng đồng (G8): hàm đọc JSON, nhãn trình độ, trạng thái thành viên, trang phân trang.
/// Model riêng: `posts/model/player_post_model.dart`, `teams/model/team_model.dart`.
/// Nguồn field: docs/agent/features/community/api.md + communityService.js.

int communityInt(dynamic value, {int fallback = 0}) {
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? fallback;
}

String communityStr(dynamic value) => (value ?? '').toString();

/// Đường dẫn file trên server (`/tep-tai-len/...`) → URL đầy đủ để hiện ảnh; rỗng/null → null (R11.5: View không gọi
/// `ApiClient` trực tiếp).
String? communityFileUrl(String? raw) => (raw == null || raw.isEmpty) ? null : ApiClient.resolveFileUrl(raw);

String? communityNullableStr(dynamic value) {
  final text = communityStr(value).trim();
  return text.isEmpty ? null : text;
}

/// Backend dùng dateStrings: true nên ngày thường là yyyy-MM-dd.
DateTime? communityDate(dynamic value) {
  final text = communityStr(value);
  if (text.length < 10) return null;
  return DateTime.tryParse(text.substring(0, 10));
}

String communityHm(dynamic value) {
  final text = communityStr(value);
  return text.length >= 5 ? text.substring(0, 5) : text;
}

const List<String> communityLevelLabels = <String>[
  'Y', 'TBY', 'TB-', 'TB', 'TB+', 'K', 'BC', 'CN',
];

String communityLevelLabel(int level) =>
    communityLevelLabels[level.clamp(1, 8).toInt() - 1];

String communityLevelRange(int from, int to) {
  if (from <= 1 && to >= 8) return 'Mọi trình độ';
  if (from == to) return communityLevelLabel(from);
  return '${communityLevelLabel(from)} – ${communityLevelLabel(to)}';
}

enum MembershipState { none, active, left, removed }

MembershipState parseMembership(dynamic value) {
  switch (communityStr(value)) {
    case 'active':
      return MembershipState.active;
    case 'left':
      return MembershipState.left;
    case 'removed':
      return MembershipState.removed;
    default:
      return MembershipState.none;
  }
}

/// Một trang kết quả danh sách (phân trang theo `batDau`).
class CommunityPage<T> {
  final List<T> items;
  final bool hasMore;
  final int nextOffset;

  const CommunityPage({
    required this.items,
    required this.hasMore,
    required this.nextOffset,
  });
}
