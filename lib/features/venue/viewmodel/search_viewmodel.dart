import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/realtime_reloader.dart';
import 'package:badminton_app/core/utils/geo_utils.dart';
import 'package:badminton_app/core/utils/location_service.dart';
import 'package:badminton_app/core/utils/text_utils.dart';
import 'package:badminton_app/features/venue/data/venue_repository.dart';
import 'package:badminton_app/features/venue/model/availability_filter.dart';
import 'package:badminton_app/features/venue/viewmodel/nearby_outcome.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/shared/model/court_model.dart';

/// State + logic của màn Tìm Sân: từ khoá (lọc ngay trên danh sách đã tải), bộ lọc lịch trống
/// ([AvailabilityFilter] → gọi backend `GET /khach/co-so`), nút GPS "Sân gần tôi", thứ tự kết quả,
/// tải lại ngầm khi realtime báo đổi.
///
/// Không dùng context/giao diện: SnackBar, mở màn bộ lọc, ô nhập từ khoá do View lo.
class SearchViewModel extends SafeChangeNotifier {
  SearchViewModel({
    List<Court> courts = const <Court>[],
    VenueRepository? repository,
  })  : _courts = courts,
        _repo = repository ?? VenueRepository.instance {
    // Kết quả lọc theo ngày/giờ/giá phụ thuộc lịch trống + giá: có đơn mới/hủy, chủ sân đổi sân/giá → tải lại ngầm.
    _realtime = RealtimeReloader(
      loai: const ['co-so', 'lich', 'dat-san'],
      onChange: () {
        if (!isDisposed && !_availability.isEmpty) runSearch(silent: true);
      },
    );
  }

  final VenueRepository _repo;
  List<Court> _courts;
  RealtimeReloader? _realtime;

  @override
  void dispose() {
    _realtime?.dispose();
    super.dispose();
  }

  /// Nhận danh sách cơ sở mới từ `AppShell`. Không thông báo: View đang dựng lại vì widget đổi.
  void syncCourts(List<Court> courts) => _courts = courts;

  // ------------------------------------------------------------- từ khoá

  String _keyword = '';
  String get keyword => _keyword;

  // Chuỗi đã bỏ dấu của từng sân, tính 1 lần (key gồm cả tên/địa chỉ để tự
  // làm mới khi dữ liệu đổi) thay vì mỗi lần gõ phím.
  final Map<String, String> _haystack = {};

  String _searchText(Court court) => _haystack.putIfAbsent(
        '${court.id}|${court.name}|${court.address}|${court.district}|${court.province}',
        () => normalizeSearch(
          '${court.name} ${court.address} ${court.district} ${court.province}',
        ),
      );

  /// Lọc NGAY khi gõ (không debounce): danh sách nằm sẵn trên máy, bỏ dấu
  /// nên gõ "san tan binh" hay "sân Tân Bình" đều ra kết quả.
  void setKeyword(String value) {
    _keyword = value;
    safeNotify();
  }

  // ------------------------------------------------------------ bộ lọc

  AvailabilityFilter _availability = const AvailabilityFilter();
  AvailabilityFilter get availability => _availability;

  // KẾT QUẢ TÌM THEO BỘ LỌC (gọi backend `GET /khach/co-so`)
  // Khi có bộ lọc (ngày/giờ, tỉnh/quận, khoảng giá) các tiêu chí được gửi lên cùng lúc
  // và backend kết hợp (AND). Có lọc giá → backend xếp giá rẻ → đắt trước; sau đó
  // có GPS → gần → xa, không có → sao cao → thấp.
  List<Court>? _remote;
  bool _searching = false;
  String? _searchError;
  int _searchSeq = 0; // bỏ kết quả của lần gọi cũ khi người dùng đổi bộ lọc liên tục

  bool get searching => _searching;
  String? get searchError => _searchError;

  /// Áp dụng bộ lọc mới (từ màn "Tìm kiếm lịch trống") rồi tìm lại.
  void applyAvailability(AvailabilityFilter filter) {
    _availability = filter;
    safeNotify();
    runSearch();
  }

  void clearAvailability() {
    _availability = const AvailabilityFilter();
    safeNotify();
    runSearch();
  }

  /// Gọi backend theo bộ lọc hiện tại. [silent]: làm mới ngầm (realtime) — không bật vòng xoay,
  /// lỗi thì giữ kết quả đang có.
  Future<void> runSearch({bool silent = false}) async {
    final filter = _availability;
    if (filter.isEmpty) {
      _searchSeq++;
      _remote = null;
      _searching = false;
      _searchError = null;
      safeNotify();
      return;
    }

    final seq = ++_searchSeq;
    if (!silent) {
      _searching = true;
      _searchError = null;
      safeNotify();
    }
    try {
      final found = await _repo.searchVenues(
        filter,
        location: _gpsOn ? _me : null,
      );
      if (isDisposed || seq != _searchSeq) return;
      _remote = found;
      _searching = false;
      safeNotify();
    } on ApiException catch (error) {
      if (isDisposed || seq != _searchSeq || (silent && _remote != null)) return;
      _remote = null;
      _searching = false;
      _searchError = error.message;
      safeNotify();
    } catch (_) {
      if (isDisposed || seq != _searchSeq || (silent && _remote != null)) return;
      _remote = null;
      _searching = false;
      _searchError = 'Không tìm được sân. Vui lòng thử lại.';
      safeNotify();
    }
  }

  // ----------------------------------------------------------- vị trí GPS
  // Một nút bật/tắt duy nhất:
  //  - Bật : hiện khoảng cách GPS và xếp sân từ gần tới xa.
  //  - Tắt : không khoảng cách, xếp theo đánh giá sao cao tới thấp.
  // Vị trí được nhớ lại sau lần lấy đầu tiên nên bật/tắt lại không xin quyền nữa.

  UserLocation? _me;
  bool _locating = false;
  bool _gpsOn = false;

  bool get locating => _locating;
  bool get gpsOn => _gpsOn;

  /// Bật/tắt GPS. Chỉ xin quyền + lấy vị trí ở lần bật đầu tiên.
  /// Trả thông báo View cần hiện (lỗi định vị / chưa sân nào có vị trí); null nếu không có gì để báo.
  Future<NearbyOutcome?> toggleGps() async {
    if (_locating) return null;

    // Tắt, hoặc bật lại khi đã có vị trí: không cần hỏi quyền nữa.
    if (_gpsOn) {
      _gpsOn = false;
      safeNotify();
      runSearch();
      return null;
    }
    if (_me != null) {
      _gpsOn = true;
      safeNotify();
      runSearch();
      return null;
    }

    _locating = true;
    safeNotify();
    try {
      final me = await LocationService.getCurrentLocation();
      if (isDisposed) return null;
      _me = me;
      _gpsOn = true;
      safeNotify();
      runSearch();
      if (!_courts.any((c) => _isBadmintonCourt(c) && c.hasLocation)) {
        return const NearbyOutcome('Chưa có sân nào cung cấp vị trí để tính khoảng cách.');
      }
      return null;
    } on LocationException catch (error) {
      if (isDisposed) return null;
      return NearbyOutcome(error.message, locationError: error);
    } finally {
      _locating = false;
      safeNotify();
    }
  }

  // ------------------------------------------------------------- kết quả

  bool _isBadmintonCourt(Court court) {
    final sport = removeDiacritics(court.sport.trim().toLowerCase());
    return sport == 'cau long';
  }

  /// Danh sách hiển thị: lọc từ khoá + chỉ sân cầu lông đang hoạt động, rồi sắp xếp.
  List<Court> get results {
    final queryTokens = normalizeSearch(_keyword)
        .split(' ')
        .where((token) => token.isNotEmpty)
        .toList();

    // Có bộ lọc: nguồn là kết quả backend (đã lọc khu vực/giờ/giá + sắp xếp).
    // Không có bộ lọc: danh sách đã tải sẵn.
    final filtering = !_availability.isEmpty;
    final source = filtering ? (_remote ?? const <Court>[]) : _courts;

    final list = source.where((court) {
      // Chỉ sân cầu lông.
      if (!_isBadmintonCourt(court)) return false;

      // Luôn ẩn sân ngưng hoạt động (không còn nút bật/tắt).
      if (!court.isActive) return false;

      if (queryTokens.isEmpty) return true;
      final text = _searchText(court);
      return queryTokens.every(text.contains);
    }).toList();

    // Đã có bộ lọc: giữ nguyên thứ tự backend (giá rẻ → đắt nếu lọc giá, rồi gần → xa / sao cao → thấp).
    if (filtering) return list;

    final me = _me;
    if (!_gpsOn || me == null) {
      // Không GPS: đánh giá sao cao → thấp (sort ổn định nên hoà giữ thứ tự gốc).
      list.sort((a, b) => b.rating.compareTo(a.rating));
      return list;
    }

    // Có GPS: gắn khoảng cách đường chim bay rồi xếp gần → xa.
    final withDistance = <Court>[];
    final without = <Court>[];
    for (final court in list) {
      if (court.hasLocation) {
        withDistance.add(
          court.copyWith(
            distanceMeters: haversineMeters(
              me.latitude,
              me.longitude,
              court.latitude!,
              court.longitude!,
            ),
          ),
        );
      } else {
        without.add(court);
      }
    }
    withDistance.sort((a, b) => a.distanceMeters!.compareTo(b.distanceMeters!));
    without.sort((a, b) => b.rating.compareTo(a.rating));
    return [...withDistance, ...without];
  }
}
