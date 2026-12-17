import 'dart:async';

import 'package:badminton_app/core/network/api_client.dart' show ApiException, NetworkErrorKind;
import 'package:badminton_app/core/network/socket_reloader.dart';
import 'package:badminton_app/core/utils/location_service.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/posts/data/player_posts_repository.dart';
import 'package:badminton_app/features/community/posts/model/player_post_model.dart';
import 'package:badminton_app/shared/model/community_filter_model.dart';

/// State + logic của tab "Tìm người chơi": hai chế độ (đang tìm đồng đội / của tôi), bộ lọc (trình độ, ngày, khu
/// vực, khung giờ, từ khóa), phân trang, tải ngầm khi socket báo đổi. Lọc và tìm chữ đều làm ở server. Không giữ
/// context; ô tìm chữ + cuộn do View giữ, đăng nhập/tab đang mở do View báo qua [syncInputs].
class PlayerPostsTabViewModel extends SafeChangeNotifier {
  PlayerPostsTabViewModel({PlayerPostsRepository? repository}) : _repo = repository ?? const PlayerPostsRepository() {
    _reloader = SocketReloader(
      events: const [
        'chat:thanh-vien-doi',
        'chat:phong-doi',
        'community:noi-dung-doi',
      ],
      onChange: () {
        if (!isDisposed && _active && _loggedIn) load(silent: true);
      },
    );
  }

  final PlayerPostsRepository _repo;
  late final SocketReloader _reloader;
  Timer? _debounce;

  // ĐẦU VÀO do View báo
  bool _active = false;
  bool _loggedIn = false;

  // BỘ LỌC
  bool _mine = false;
  String _query = '';
  LevelRange _level = kAllCommunityLevels;
  DateTime? _date;
  CommunityArea _area = kNoCommunityArea;
  Set<String> _timeSlots = const <String>{};

  // DỮ LIỆU (phân trang: cuộn gần cuối thì tải tiếp)
  List<PlayerPost> _posts = const [];
  List<MyPostItem> _myPosts = const [];
  bool _hasMore = false;
  bool _loadingMore = false;
  int _nextOffset = 0;
  bool _loading = false;
  String? _error;

  /// Lỗi kết nối của lần tải gần nhất (G11.I11): thẻ lỗi + banner đỏ đáy; Cộng đồng không lưu offline (Q14).
  NetworkErrorKind? _netKind;
  int _requestId = 0;

  bool get mine => _mine;
  LevelRange get level => _level;
  DateTime? get date => _date;
  CommunityArea get area => _area;
  Set<String> get timeSlots => _timeSlots;
  List<PlayerPost> get posts => _posts;
  List<MyPostItem> get myPosts => _myPosts;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get loading => _loading;
  String? get error => _error;
  NetworkErrorKind? get netKind => _netKind;

  /// Danh sách đang xem đã có dòng nào chưa (để biết tải lỗi có nên hiện thẻ lỗi thay cho danh sách).
  bool get currentEmpty => _mine ? _myPosts.isEmpty : _posts.isEmpty;

  /// View báo tab đang mở và trạng thái đăng nhập (gọi ở `initState` và mỗi `didUpdateWidget`; không notify
  /// riêng trừ khi thật sự đổi state). Vừa mở tab / vừa đăng nhập → tải; vừa đăng xuất → xóa danh sách.
  void syncInputs({required bool active, required bool isLoggedIn}) {
    final wasActive = _active;
    final wasLoggedIn = _loggedIn;
    _active = active;
    _loggedIn = isLoggedIn;
    if (active && isLoggedIn && (!wasActive || !wasLoggedIn)) {
      load(silent: _posts.isNotEmpty || _myPosts.isNotEmpty);
    }
    if (!isLoggedIn && wasLoggedIn) {
      _requestId++;
      _posts = const [];
      _myPosts = const [];
      _loading = false;
      _netKind = null;
      safeNotify();
    }
  }

  /// Chữ trong ô tìm đổi: tải lại sau 450ms không gõ thêm (chỉ ở chế độ "Đang tìm đồng đội").
  void onQueryChanged(String text) {
    _query = text;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!isDisposed && _loggedIn && !_mine) load();
    });
  }

  /// Bấm tìm trên bàn phím: tải ngay.
  Future<void> submitSearch() {
    _debounce?.cancel();
    return load();
  }

  void applyFilters({
    required LevelRange level,
    required DateTime? date,
    required CommunityArea area,
    required Set<String> timeSlots,
  }) {
    _level = level;
    _date = date;
    _area = area;
    _timeSlots = timeSlots;
    safeNotify();
    load();
  }

  Future<void> setMine(bool value) {
    _mine = value;
    _error = null;
    _netKind = null;
    safeNotify();
    return load();
  }

  Future<CommunityPage<PlayerPost>> _fetchPage({int offset = 0}) async {
    // Có quyền vị trí → bài gần nhà trước; không có → mới đăng trước (server quyết định thứ tự).
    final location = await LocationService.tryGetLocation();
    final all = isAllCommunityLevels(_level);
    return _repo.fetchPosts(
      query: _query,
      levelFrom: all ? null : _level.min,
      levelTo: all ? null : _level.max,
      date: _date,
      province: _area.province,
      district: _area.district,
      timeSlots: _timeSlots,
      latitude: location?.latitude,
      longitude: location?.longitude,
      offset: offset,
    );
  }

  /// Tải lại từ đầu. [silent]: tải ngầm (không phủ vòng xoay, lỗi kết nối bị bỏ qua nếu đang có dữ liệu).
  Future<void> load({bool silent = false}) async {
    if (!_loggedIn) return;
    final requestId = ++_requestId;
    if (!isDisposed && !silent) {
      _loading = true;
      _error = null;
      _netKind = null;
      safeNotify();
    }
    try {
      if (_mine) {
        final items = await _repo.fetchMyPosts();
        if (isDisposed || requestId != _requestId) return;
        _myPosts = items;
        _loading = false;
        _error = null;
        _netKind = null;
        safeNotify();
      } else {
        final page = await _fetchPage();
        if (isDisposed || requestId != _requestId) return;
        _posts = page.items;
        _hasMore = page.hasMore;
        _nextOffset = page.nextOffset;
        _loadingMore = false;
        _loading = false;
        _error = null;
        _netKind = null;
        safeNotify();
      }
    } on ApiException catch (error) {
      if (isDisposed || requestId != _requestId) return;
      if (error.isConnectionError) {
        // Tải ngầm lỗi mà đang có dữ liệu thì bỏ qua; còn lại hiện thẻ lỗi + banner đỏ đáy.
        if (silent && !currentEmpty) return;
        _loading = false;
        _error = null;
        _netKind = error.networkKind;
        safeNotify();
        return;
      }
      _loading = false;
      _error = error.message;
      safeNotify();
    } catch (_) {
      if (isDisposed || requestId != _requestId) return;
      _loading = false;
      _error = 'Chưa tải được danh sách bài tìm đồng đội. Vui lòng thử lại.';
      safeNotify();
    }
  }

  /// Cuộn gần cuối danh sách thì tải trang kế (chỉ chế độ "Đang tìm đồng đội").
  Future<void> loadMore() async {
    if (_mine || _loading || _loadingMore || !_hasMore || !_loggedIn) return;
    final requestId = _requestId;
    _loadingMore = true;
    safeNotify();
    try {
      final page = await _fetchPage(offset: _nextOffset);
      if (isDisposed || requestId != _requestId) return;
      final known = _posts.map((p) => p.id).toSet();
      _posts = [..._posts, ...page.items.where((p) => !known.contains(p.id))];
      _hasMore = page.hasMore;
      _nextOffset = page.nextOffset;
      _loadingMore = false;
      safeNotify();
    } catch (_) {
      if (!isDisposed) {
        _loadingMore = false;
        safeNotify();
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _reloader.dispose();
    super.dispose();
  }
}
