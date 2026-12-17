import 'package:badminton_app/core/storage/local_cache.dart';

/// Bản lưu offline của cơ sở (G11.I3, I4, I6; NGHIEP_VU_G11 §12; Q12 đã chốt: 10 sân đã xem, 10 sân yêu thích).
///
/// - **Danh sách Trang chủ**: nguyên JSON `GET /khach/co-so/danh-sach`.
/// - **Sân đã xem gần nhất** (tối đa [maxViewed]): chi tiết cơ sở + bảng giá, trùng thì đưa lên đầu, vượt thì bỏ cũ nhất.
/// - **Sân yêu thích** (tối đa [maxFavorites], riêng từng tài khoản): danh sách id + chi tiết tải ngầm.
///
/// Giá/giờ mở cửa trong bản lưu có thể đã đổi: chỉ để xem, giá thật do backend tính lại khi đặt.
class VenueOfflineStore {
  VenueOfflineStore._();

  /// Q12: số sân đã xem được giữ lại.
  static const int maxViewed = 10;

  /// Q12: số sân yêu thích được tải ngầm.
  static const int maxFavorites = 10;

  static const String _homeKey = 'home_venues';
  static const String _viewedIndexKey = 'viewed_index';
  static const String _favIdsKey = 'fav_ids';

  // ---------------------------------------------------------------- Trang chủ

  static Future<void> saveHomeList(List<dynamic> rawList) =>
      LocalCache.write(_homeKey, rawList);

  static Future<CacheEntry?> loadHomeList() async {
    final entry = await LocalCache.read(_homeKey);
    return entry != null && entry.data is List ? entry : null;
  }

  // ------------------------------------------------------- sân đã xem gần nhất

  static String _viewedKey(int id) => 'viewed_$id';

  /// Lưu chi tiết 1 cơ sở vừa mở thành công (`detail`) kèm bảng giá nếu đã có (`prices`).
  static Future<void> saveViewed(
    int venueId, {
    required Map<String, dynamic> detail,
    List<Map<String, dynamic>>? prices,
  }) async {
    final index = await _readIndex();
    index
      ..remove(venueId)
      ..insert(0, venueId);
    while (index.length > maxViewed) {
      final dropped = index.removeLast();
      await LocalCache.remove(_viewedKey(dropped));
    }
    // Giữ bảng giá cũ nếu lần này chưa tải được.
    final old = await LocalCache.read(_viewedKey(venueId));
    final oldPrices = old?.data is Map ? (old!.data as Map)['prices'] : null;
    await LocalCache.write(_viewedKey(venueId), <String, dynamic>{
      'detail': detail,
      'prices': prices ?? oldPrices,
    });
    await LocalCache.write(_viewedIndexKey, index);
  }

  /// Cập nhật riêng bảng giá của sân đã lưu (nếu có).
  static Future<void> savePrices(int venueId, List<Map<String, dynamic>> prices) async {
    final old = await LocalCache.read(_viewedKey(venueId));
    if (old?.data is! Map) return;
    final map = Map<String, dynamic>.from(old!.data as Map);
    map['prices'] = prices;
    await LocalCache.write(_viewedKey(venueId), map);
  }

  /// Bản lưu của 1 cơ sở: ưu tiên mục "đã xem", rồi tới "yêu thích" của tài khoản [userId].
  static Future<VenueOfflineEntry?> load(int venueId, {int? userId}) async {
    final viewed = await LocalCache.read(_viewedKey(venueId));
    final fromViewed = _toEntry(viewed);
    if (fromViewed != null) return fromViewed;
    if (userId != null) {
      final fav = await LocalCache.read(_favKey(venueId), userId: userId);
      return _toEntry(fav);
    }
    return null;
  }

  static VenueOfflineEntry? _toEntry(CacheEntry? entry) {
    if (entry == null || entry.data is! Map) return null;
    final map = (entry.data as Map).cast<String, dynamic>();
    final detail = map['detail'];
    if (detail is! Map) return null;
    final prices = map['prices'];
    return VenueOfflineEntry(
      detail: detail.cast<String, dynamic>(),
      prices: prices is List
          ? [for (final p in prices) if (p is Map) p.cast<String, dynamic>()]
          : null,
      savedAt: entry.savedAt,
    );
  }

  static Future<List<int>> _readIndex() async {
    final entry = await LocalCache.read(_viewedIndexKey);
    final data = entry?.data;
    if (data is! List) return <int>[];
    return [for (final v in data) if (v is num) v.toInt()];
  }

  // ------------------------------------------------------------ sân yêu thích

  static String _favKey(int id) => 'fav_$id';

  /// Danh sách id sân yêu thích đã lưu của [userId] (theo thứ tự máy chủ trả về).
  static Future<List<String>> loadFavoriteIds(int userId) async {
    final entry = await LocalCache.read(_favIdsKey, userId: userId);
    final data = entry?.data;
    if (data is! List) return const <String>[];
    return [for (final v in data) v.toString()];
  }

  /// Thời điểm ghi danh sách id yêu thích (null nếu chưa có bản lưu).
  static Future<DateTime?> favoriteIdsSavedAt(int userId) async {
    final entry = await LocalCache.read(_favIdsKey, userId: userId);
    return entry?.savedAt;
  }

  /// Ghi danh sách id yêu thích; chi tiết của sân không còn yêu thích bị xóa.
  static Future<void> saveFavoriteIds(int userId, List<String> ids) async {
    final old = await loadFavoriteIds(userId);
    await LocalCache.write(_favIdsKey, ids, userId: userId);
    for (final id in old.where((id) => !ids.contains(id))) {
      final venueId = int.tryParse(id);
      if (venueId != null) await LocalCache.remove(_favKey(venueId), perUser: true);
    }
  }

  /// Sân yêu thích đã có bản lưu chi tiết mới (trong [maxAge]) → bỏ qua khi tải ngầm.
  static Future<bool> hasFreshFavorite(
    int userId,
    int venueId, {
    Duration maxAge = const Duration(hours: 6),
  }) async {
    final entry = await LocalCache.read(_favKey(venueId), userId: userId);
    if (entry == null) return false;
    return DateTime.now().difference(entry.savedAt) < maxAge;
  }

  static Future<void> saveFavoriteDetail(
    int userId,
    int venueId, {
    required Map<String, dynamic> detail,
    List<Map<String, dynamic>>? prices,
  }) =>
      LocalCache.write(
        _favKey(venueId),
        <String, dynamic>{'detail': detail, 'prices': prices},
        userId: userId,
      );
}

/// Chi tiết 1 cơ sở đọc từ bản lưu.
class VenueOfflineEntry {
  final Map<String, dynamic> detail;
  final List<Map<String, dynamic>>? prices;
  final DateTime savedAt;

  const VenueOfflineEntry({
    required this.detail,
    required this.prices,
    required this.savedAt,
  });

  String get savedAtLabel => 'Dữ liệu lưu lúc ${LocalCache.formatSavedAt(savedAt)}';
}
