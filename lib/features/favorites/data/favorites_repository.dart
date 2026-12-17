import 'package:shared_preferences/shared_preferences.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/storage/local_cache.dart';
import 'package:badminton_app/core/storage/venue_offline_store.dart';
import 'package:badminton_app/features/favorites/data/favorites_api.dart';

/// Nguồn dữ liệu sân yêu thích: gọi API, lưu danh sách của khách trên máy, bản lưu offline,
/// gộp sân khách đã thả tim với tài khoản. Không giữ state hiển thị (việc của `FavoritesViewModel`).
///
/// Phụ thuộc sang feature khác được truyền qua constructor (lắp ở `main.dart`) để feature
/// `favorites` không import `auth`/`venue_detail`.
class FavoritesRepository {
  FavoritesRepository({
    required int? Function() currentUserId,
    required Future<void> Function(int userId, int venueId) prefetchVenueDetail,
  })  : _currentUserId = currentUserId,
        _prefetchVenueDetail = prefetchVenueDetail;

  final int? Function() _currentUserId;
  final Future<void> Function(int userId, int venueId) _prefetchVenueDetail;

  /// Khóa SharedPreferences lưu sân yêu thích của khách chưa đăng nhập. Không bắt đầu bằng `cache_v`
  /// nên không bị `LocalCache.clearUserData()` xóa khi đăng xuất.
  static const String _guestKey = 'favorites_guest_v1';

  // ---- phiên ----

  bool get isSignedIn => ApiClient.hasToken;

  /// Mã người dùng đang đăng nhập (null nếu chưa).
  int? get currentUserId => _currentUserId();

  /// Còn đúng phiên [userId] (chưa đăng xuất / đổi tài khoản giữa chừng).
  bool isSameSession(int? userId) => ApiClient.hasToken && _currentUserId() == userId;

  // ---- danh sách của khách (lưu trên máy) ----

  Future<Set<String>> readGuestIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_guestKey) ?? const <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> writeGuestIds(Iterable<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = ids.toList();
      if (list.isEmpty) {
        await prefs.remove(_guestKey);
      } else {
        await prefs.setStringList(_guestKey, list);
      }
    } catch (_) {
      // Không lưu được thì chỉ mất việc nhớ sân yêu thích trên máy, không chặn thao tác.
    }
  }

  // ---- bản lưu offline của tài khoản ----

  Future<List<String>> loadSavedIds(int userId) => VenueOfflineStore.loadFavoriteIds(userId);

  Future<void> saveIds(int userId, Iterable<String> ids) =>
      VenueOfflineStore.saveFavoriteIds(userId, ids.toList());

  /// Nhãn "Dữ liệu lưu lúc …" của bản lưu; null nếu chưa có.
  Future<String?> savedAtLabel(int userId) async {
    final at = await VenueOfflineStore.favoriteIdsSavedAt(userId);
    return at == null ? null : 'Dữ liệu lưu lúc ${LocalCache.formatSavedAt(at)}';
  }

  // ---- máy chủ ----

  /// Danh sách mã cơ sở yêu thích của tài khoản. Đã có bản lưu thì chờ ngắn rồi báo lỗi mạng (G11.I1).
  Future<Set<String>> fetchServerIds({required bool hasSaved}) =>
      FavoritesApi.fetch(timeout: hasSaved ? ApiClient.cachedRefreshTimeout : null);

  /// Thêm ([add] = true) hoặc bỏ yêu thích một sân trên máy chủ.
  Future<void> setRemote(int venueId, {required bool add}) =>
      add ? FavoritesApi.add(venueId) : FavoritesApi.remove(venueId);

  /// Gửi các sân yêu thích của khách lên tài khoản. Trả về sân đã gửi được và sân còn chờ (lỗi mạng...).
  /// Sân không còn hoạt động (404) hoặc sân mẫu không có trên máy chủ thì bỏ.
  Future<({Set<String> synced, Set<String> pending})> syncGuestIds(
    int? userId,
    Set<String> guestIds,
    Set<String> serverIds,
  ) async {
    final synced = <String>{};
    final pending = <String>{};
    final todo = guestIds
        .where((id) => !serverIds.contains(id) && int.tryParse(id) != null)
        .toList();
    for (var i = 0; i < todo.length; i++) {
      // Đăng xuất / đổi tài khoản giữa chừng: dừng, phần còn lại chờ lần sau.
      if (!isSameSession(userId)) {
        pending.addAll(todo.skip(i));
        break;
      }
      final id = todo[i];
      try {
        await FavoritesApi.add(int.parse(id));
        synced.add(id);
      } on ApiException catch (error) {
        if (error.isNotFound) continue;
        pending.add(id);
        if (error.isConnectionError) {
          pending.addAll(todo.skip(i + 1));
          break;
        }
      } catch (_) {
        pending.add(id);
      }
    }
    return (synced: synced, pending: pending);
  }

  /// Tải ngầm chi tiết từng sân yêu thích (tối đa [VenueOfflineStore.maxFavorites], bỏ qua sân đã có
  /// bản lưu mới) để xem offline (G11.I6). Mất mạng thì dừng cả lượt.
  Future<void> prefetchDetails(int userId, Iterable<String> ids) async {
    for (final id in ids.take(VenueOfflineStore.maxFavorites).toList()) {
      final venueId = int.tryParse(id);
      if (venueId == null) continue;
      if (!isSameSession(userId)) break;
      try {
        await _prefetchVenueDetail(userId, venueId);
      } on ApiException catch (error) {
        if (error.isConnectionError) break; // mất mạng: dừng cả lượt
      } catch (_) {}
    }
  }
}
