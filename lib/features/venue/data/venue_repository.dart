import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/storage/local_cache.dart';
import 'package:badminton_app/core/storage/venue_offline_store.dart';
import 'package:badminton_app/core/utils/location_service.dart';
import 'package:badminton_app/features/venue/data/venue_api.dart';
import 'package:badminton_app/features/venue/data/venue_detail_api.dart';
import 'package:badminton_app/features/venue/model/availability_filter.dart';
import 'package:badminton_app/features/venue/model/venue_detail_model.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/favorite_source.dart';

/// Chi tiết cơ sở lấy từ bản lưu trên máy (mất mạng).
typedef VenueOfflineDetail = ({
  VenueDetail detail,
  List<PriceRow>? prices,
  DateTime savedAt,
  String savedAtLabel,
});

/// Danh sách cơ sở lấy từ bản lưu trên máy (mất mạng).
typedef VenueOfflineList = ({List<Court> courts, DateTime savedAt, String savedAtLabel});

/// Nguồn dữ liệu cơ sở dùng chung cho Trang chủ, Tìm kiếm, Chi tiết sân (và các nơi cần đánh giá):
/// danh sách, tìm theo bộ lọc, chi tiết, bảng giá, đánh giá; cache trong bộ nhớ + bản lưu offline
/// (`VenueOfflineStore`). `VenueApi`/`VenueDetailApi` chỉ gọi mạng. Không giữ state hiển thị
/// (việc của các ViewModel).
///
/// Dùng chung một instance ([instance]) để cache dùng chung giữa các màn.
class VenueRepository {
  VenueRepository();

  /// Instance dùng chung cho cả ứng dụng.
  static final VenueRepository instance = VenueRepository();

  // ------------------------------------------------------------ danh sách

  // Cache ngắn hạn: mở lại Trang chủ/Tìm kiếm trong 60s không gọi lại backend.
  static const Duration _listTtl = Duration(seconds: 60);
  List<Court>? _listCache;
  DateTime? _listCachedAt;
  Future<List<Court>>? _listInflight;

  void clearListCache() {
    _listCache = null;
    _listCachedAt = null;
  }

  /// Mọi cơ sở đang hoạt động và còn sân con.
  /// [force] = true (kéo để làm mới) bỏ qua cache. Nhiều nơi gọi cùng lúc chỉ tạo 1 request.
  Future<List<Court>> fetchVenues({bool force = false}) {
    final cached = _listCache;
    final at = _listCachedAt;
    if (!force && cached != null && at != null && DateTime.now().difference(at) < _listTtl) {
      return Future.value(cached);
    }
    return _listInflight ??= _downloadList().whenComplete(() => _listInflight = null);
  }

  Future<List<Court>> _downloadList() async {
    // Đã có bản lưu (trong bộ nhớ hoặc trên máy) thì chờ ngắn (~8 giây) rồi dùng bản lưu (G11.I1).
    final hasSaved = _listCache != null || await VenueOfflineStore.loadHomeList() != null;
    final data = await VenueApi.fetchVenueListRaw(
      timeout: hasSaved ? ApiClient.cachedRefreshTimeout : null,
    );
    final venues = VenueApi.parseVenueList(data);
    _listCache = venues;
    _listCachedAt = DateTime.now();
    // Thành công thì ghi đè bản lưu (G11.I3); thất bại thì bản lưu cũ được giữ nguyên.
    VenueOfflineStore.saveHomeList(data);
    return venues;
  }

  /// Danh sách cơ sở đã lưu trên máy (dùng khi lỗi mạng). Null nếu chưa có bản lưu.
  Future<VenueOfflineList?> loadOfflineList() async {
    final entry = await VenueOfflineStore.loadHomeList();
    if (entry == null) return null;
    final courts = VenueApi.parseVenueList(entry.data as List);
    if (courts.isEmpty) return null;
    return (
      courts: courts,
      savedAt: entry.savedAt,
      savedAtLabel: 'Dữ liệu lưu lúc ${LocalCache.formatSavedAt(entry.savedAt)}',
    );
  }

  /// Tìm theo bộ lọc (ngày/giờ, khu vực, khoảng giá), mọi tiêu chí kết hợp (AND). Không cache.
  Future<List<Court>> searchVenues(AvailabilityFilter filter, {UserLocation? location}) =>
      VenueApi.searchVenues(filter, location: location);

  // ------------------------------------------------------------- chi tiết

  // Cache theo cơ sở (2 phút): mở lại màn chi tiết không gọi lại backend.
  static const Duration _detailTtl = Duration(minutes: 2);
  final Map<int, ({DateTime at, VenueDetail data})> _detailCache = {};
  final Map<int, ({DateTime at, List<PriceRow> data})> _priceCache = {};
  final Map<int, ({DateTime at, ReviewPage data})> _reviewCache = {};

  static bool _fresh(DateTime at) => DateTime.now().difference(at) < _detailTtl;

  Future<VenueDetail> fetchDetail(int venueId, {bool force = false}) async {
    final hit = _detailCache[venueId];
    if (!force && hit != null && _fresh(hit.at)) return hit.data;
    // Đã có bản lưu thì chờ ngắn (~8 giây) rồi dùng bản lưu (G11.I1).
    final userId = CurrentSession.current?.userId;
    final hasSaved =
        hit != null || await VenueOfflineStore.load(venueId, userId: userId) != null;
    final raw = await VenueDetailApi.fetchDetailRaw(
      venueId,
      timeout: hasSaved ? ApiClient.cachedRefreshTimeout : null,
    );
    if (raw == null) {
      throw const ApiException('Dữ liệu chi tiết cơ sở không hợp lệ.');
    }
    final detail = VenueDetail.fromJson(raw);
    _detailCache[venueId] = (at: DateTime.now(), data: detail);
    // G11.I4: ghi vào N sân đã xem gần nhất (trùng thì lên đầu, vượt thì bỏ cũ nhất).
    VenueOfflineStore.saveViewed(venueId, detail: raw);
    // Sân đang yêu thích: làm mới luôn bản lưu của danh sách yêu thích (G11.I6).
    if (userId != null && FavoriteSource.current.isFavorite('$venueId')) {
      VenueOfflineStore.saveFavoriteDetail(userId, venueId, detail: raw);
    }
    return detail;
  }

  /// Chi tiết cơ sở lấy từ bản lưu trên máy (dùng khi lỗi mạng); null nếu chưa có.
  Future<VenueOfflineDetail?> loadOfflineDetail(int venueId) async {
    final entry =
        await VenueOfflineStore.load(venueId, userId: CurrentSession.current?.userId);
    if (entry == null) return null;
    try {
      return (
        detail: VenueDetail.fromJson(entry.detail),
        prices: entry.prices == null ? null : VenueDetailApi.parsePrices(entry.prices!),
        savedAt: entry.savedAt,
        savedAtLabel: entry.savedAtLabel,
      );
    } catch (_) {
      return null; // bản lưu hỏng/khác phiên bản
    }
  }

  /// Tải ngầm chi tiết + bảng giá của 1 sân yêu thích để xem offline (G11.I6).
  /// Bỏ qua nếu đã có bản lưu còn mới. Lỗi mạng thì ném ra để người gọi dừng cả lượt.
  Future<void> prefetchFavorite(int userId, int venueId) async {
    if (await VenueOfflineStore.hasFreshFavorite(userId, venueId)) return;
    final raw = await VenueDetailApi.fetchDetailRaw(
      venueId,
      timeout: ApiClient.cachedRefreshTimeout,
    );
    if (raw == null) return;
    List<Map<String, dynamic>>? prices;
    try {
      final courts = VenueDetail.fromJson(raw).courts;
      if (courts.isNotEmpty) {
        prices = await VenueDetailApi.fetchPricesRaw(courts.first.id);
      }
    } on ApiException catch (e) {
      if (e.isConnectionError) rethrow;
    } catch (_) {}
    await VenueOfflineStore.saveFavoriteDetail(userId, venueId, detail: raw, prices: prices);
  }

  /// Bảng giá của sân con [courtId]. Cache 2 phút theo cơ sở ([venueId]) hoặc theo sân.
  Future<List<PriceRow>> fetchPrices(int courtId, {int? venueId, bool force = false}) async {
    final key = venueId ?? -courtId;
    final hit = _priceCache[key];
    if (!force && hit != null && _fresh(hit.at)) return hit.data;
    final raw = await VenueDetailApi.fetchPricesRaw(courtId);
    final rows = VenueDetailApi.parsePrices(raw);
    _priceCache[key] = (at: DateTime.now(), data: rows);
    // Ghi kèm bản lưu của sân đã xem (G11.I4) để mất mạng vẫn xem được bảng giá.
    if (venueId != null) VenueOfflineStore.savePrices(venueId, raw);
    return rows;
  }

  // ------------------------------------------------------------- đánh giá

  /// Danh sách đánh giá. Trang 1 được cache 2 phút; trang sau luôn gọi mới.
  Future<ReviewPage> fetchReviews(int venueId, {int page = 1, bool force = false}) async {
    final hit = _reviewCache[venueId];
    if (page == 1 && !force && hit != null && _fresh(hit.at)) return hit.data;
    final result = await VenueDetailApi.fetchReviews(venueId, page: page);
    if (page == 1) _reviewCache[venueId] = (at: DateTime.now(), data: result);
    return result;
  }

  /// Bỏ cache danh sách đánh giá + chi tiết (điểm TB/số lượt đổi) để lần mở sau tải lại.
  void invalidateReviews(int venueId) {
    _reviewCache.remove(venueId);
    _detailCache.remove(venueId);
  }

  /// Gửi đánh giá mới ([editing] = false) hoặc sửa đánh giá ([editing] = true; [bookingId] là buổi
  /// đang giữ đánh giá). Thành công thì bỏ cache; lỗi 409 khoá đánh giá
  /// (`REVIEW_EXISTS`/`REVIEW_EDIT_EXPIRED`/`REVIEW_HIDDEN`) cũng bỏ cache rồi ném lại lỗi.
  Future<ReviewResult> submitReview({
    required int venueId,
    required int bookingId,
    required int stars,
    required String content,
    bool editing = false,
  }) async {
    try {
      final result = editing
          ? await VenueDetailApi.updateReview(bookingId: bookingId, stars: stars, content: content)
          : await VenueDetailApi.postReview(bookingId: bookingId, stars: stars, content: content);
      invalidateReviews(venueId);
      return result;
    } on ApiException catch (e) {
      if (e.code == 'REVIEW_EXISTS' ||
          e.code == 'REVIEW_EDIT_EXPIRED' ||
          e.code == 'REVIEW_HIDDEN') {
        invalidateReviews(venueId);
      }
      rethrow;
    }
  }

  /// Xoá đánh giá của mình ([bookingId] là buổi đang giữ đánh giá) rồi bỏ cache của cơ sở.
  Future<void> deleteReview({required int venueId, required int bookingId}) async {
    await VenueDetailApi.deleteReview(bookingId);
    invalidateReviews(venueId);
  }
}
