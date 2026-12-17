import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/realtime_reloader.dart';
import 'package:badminton_app/core/utils/geo_utils.dart';
import 'package:badminton_app/core/utils/location_service.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/venue/data/venue_repository.dart';
import 'package:badminton_app/features/venue/viewmodel/nearby_outcome.dart';
import 'package:badminton_app/shared/model/court_model.dart';

/// State + logic của Trang chủ (R12.1). **Một instance dùng chung** do `AppShell` tạo (Tìm kiếm, Yêu thích,
/// Lịch đặt cũng cần danh sách cơ sở): tải danh sách cơ sở từ API (kèm bản lưu offline), nghe realtime
/// `co-so`/`danh-gia`, lọc sân cầu lông đang hoạt động (thẻ sân) và chế độ "gần tôi"
/// (định vị, gắn khoảng cách đường chim bay, xếp gần → xa).
///
/// Không dùng context/giao diện: SnackBar và nút "Cài đặt"/"Bật GPS" do View lo.
class HomeViewModel extends SafeChangeNotifier {
  HomeViewModel({VenueRepository? repository}) : _repo = repository ?? VenueRepository.instance;

  final VenueRepository _repo;

  // DANH SÁCH CƠ SỞ TỪ API

  /// Danh sách cơ sở tải từ backend (Court.id = maCoSo), chưa lọc.
  List<Court> _courts = <Court>[];

  bool _loadingCourts = true;
  String? _courtsError;

  /// Lỗi kết nối khi tải danh sách cơ sở (G11.I3/I9): hiện thẻ thông báo + banner đỏ đáy ở Trang chủ.
  NetworkErrorKind? _courtsNetworkKind;

  /// Có giá trị khi danh sách đang hiển thị là **bản lưu trên máy** ("Dữ liệu lưu lúc …").
  String? _courtsSavedAtLabel;

  /// Toàn bộ cơ sở đã tải (Tìm kiếm, Yêu thích, Lịch đặt, mở chi tiết từ thông báo dùng danh sách này).
  List<Court> get allCourts => _courts;

  bool get loadingCourts => _loadingCourts;
  String? get courtsError => _courtsError;
  NetworkErrorKind? get courtsNetworkKind => _courtsNetworkKind;
  String? get courtsSavedAtLabel => _courtsSavedAtLabel;

  /// [silent]: làm mới ngầm khi realtime báo đổi — không bật vòng xoay, lỗi mạng thì giữ danh sách cũ.
  Future<void> loadCourts({bool force = false, bool silent = false}) async {
    if (!silent) {
      _loadingCourts = true;
      _courtsError = null;
      _courtsNetworkKind = null;
      safeNotify();
    }

    try {
      final venues = await _repo.fetchVenues(force: force);
      if (isDisposed) return;

      _courts = venues;
      _loadingCourts = false;
      _courtsError = null;
      _courtsNetworkKind = null;
      _courtsSavedAtLabel = null;
      safeNotify();
    } on ApiException catch (error) {
      // Làm mới ngầm (realtime) không báo lỗi, giữ danh sách đang có.
      if (isDisposed || silent) return;

      if (error.isConnectionError) {
        // Lỗi mạng: nạp bản lưu thay vì lỗi toàn trang (G11.I3).
        final saved = _courts.isEmpty ? await _repo.loadOfflineList() : null;
        if (isDisposed) return;
        _loadingCourts = false;
        _courtsError = null;
        _courtsNetworkKind = error.networkKind;
        if (saved != null) {
          _courts = saved.courts;
          _courtsSavedAtLabel = saved.savedAtLabel;
        }
        safeNotify();
        return;
      }

      _loadingCourts = false;
      _courtsError = error.message;
      safeNotify();
    } catch (_) {
      if (isDisposed || silent) return;

      _loadingCourts = false;
      _courtsError = 'Không tải được danh sách sân. Vui lòng thử lại.';
      safeNotify();
    }
  }

  RealtimeReloader? _venuesReloader;

  /// Bật nghe realtime: chủ sân đổi cơ sở/sân/giá/đánh giá → tải lại ngầm danh sách (`du-lieu:doi`).
  void startRealtime() {
    _venuesReloader ??= RealtimeReloader(
      loai: const ['co-so', 'danh-gia'],
      onChange: () {
        if (!isDisposed) loadCourts(force: true, silent: true);
      },
    );
  }

  void stopRealtime() {
    _venuesReloader?.dispose();
    _venuesReloader = null;
  }

  @override
  void dispose() {
    stopRealtime();
    super.dispose();
  }

  // "GẦN TÔI"

  /// Vị trí người dùng sau khi bấm nút định vị; null = chưa bật chế độ "gần tôi".
  UserLocation? _userLocation;
  bool _locating = false;

  /// true = chip "Sân gần tôi" (xếp gần → xa); false = nút GPS (chỉ hiện khoảng cách, giữ nguyên thứ tự).
  bool _sortNearby = false;

  bool get locating => _locating;
  bool get nearbyActive => _userLocation != null;
  bool get sortNearby => _sortNearby;

  /// Ngày hiện tại hiển thị ở đầu Trang chủ, ví dụ "Thứ hai, 05/10/2026".
  String get currentDateLabel {
    final now = DateTime.now();
    const weekdays = [
      'Thứ hai',
      'Thứ ba',
      'Thứ tư',
      'Thứ năm',
      'Thứ sáu',
      'Thứ bảy',
      'Chủ nhật',
    ];
    return '${weekdays[now.weekday - 1]}, '
        '${now.day.toString().padLeft(2, '0')}/'
        '${now.month.toString().padLeft(2, '0')}/'
        '${now.year}';
  }

  /// Thẻ sân hiển thị: chỉ sân cầu lông đang hoạt động; đã bật "gần tôi" thì gắn khoảng cách
  /// (và xếp gần → xa nếu [sortNearby]).
  List<Court> get courts {
    var active = _courts.where((court) => court.isActive && _isBadminton(court)).toList();
    final me = _userLocation;
    if (me != null) {
      active = _sortByDistance(active, me, sort: _sortNearby);
    }
    return active;
  }

  bool _isBadminton(Court court) {
    final sport = court.sport.trim().toLowerCase();
    return sport == 'cầu lông' || sport == 'cau long';
  }

  /// Gắn khoảng cách (đường chim bay) vào từng sân có toạ độ rồi xếp từ gần tới xa.
  /// Sân chưa có toạ độ xếp cuối, không hiện khoảng cách.
  List<Court> _sortByDistance(List<Court> courts, UserLocation me, {bool sort = true}) {
    final withDistance = <Court>[];
    final without = <Court>[];
    for (final court in courts) {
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
    if (!sort) {
      // Chỉ gắn khoảng cách, giữ nguyên thứ tự danh sách gốc.
      return [
        for (final court in courts)
          court.hasLocation
              ? withDistance.firstWhere((item) => item.id == court.id)
              : court,
      ];
    }
    withDistance.sort((a, b) => a.distanceMeters!.compareTo(b.distanceMeters!));
    return [...withDistance, ...without];
  }

  /// Nút định vị: xin quyền → lấy vị trí → gắn khoảng cách tới các sân.
  /// [sort] = true: chip "Sân gần tôi" (xếp gần → xa). false: nút GPS, chỉ hiện khoảng cách.
  /// Trả thông báo View cần hiện; null nếu đang định vị dở hoặc màn đã đóng.
  Future<NearbyOutcome?> findNearby({bool sort = true}) async {
    if (_locating) return null;
    _locating = true;
    safeNotify();
    try {
      final me = await LocationService.getCurrentLocation();
      if (isDisposed) return null;

      final located = _courts
          .where((court) => court.isActive && _isBadminton(court) && court.hasLocation)
          .length;
      if (located == 0) {
        return const NearbyOutcome('Chưa có sân nào cung cấp vị trí để tính khoảng cách.');
      }

      _userLocation = me;
      _sortNearby = sort;
      safeNotify();
      return NearbyOutcome(
        sort
            ? 'Đã sắp xếp các sân từ gần tới xa.'
            : 'Đã hiển thị khoảng cách tới các sân.',
      );
    } on LocationException catch (error) {
      if (isDisposed) return null;
      return NearbyOutcome(error.message, locationError: error);
    } finally {
      _locating = false;
      safeNotify();
    }
  }

  /// Tắt chế độ "gần tôi" (bấm dòng chú thích dưới tiêu đề danh sách).
  void clearNearby() {
    _userLocation = null;
    _sortNearby = false;
    safeNotify();
  }
}
