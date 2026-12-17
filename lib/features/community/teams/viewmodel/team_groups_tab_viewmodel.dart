import 'dart:async';

import 'package:badminton_app/core/network/api_client.dart' show ApiException, NetworkErrorKind;
import 'package:badminton_app/core/network/socket_reloader.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart' show CommunityPage;
import 'package:badminton_app/features/community/teams/data/teams_repository.dart';
import 'package:badminton_app/features/community/teams/model/team_model.dart';
import 'package:badminton_app/shared/model/community_filter_model.dart';

/// State + logic của tab "Đội nhóm": hai chế độ (khám phá nhóm / của tôi), bộ lọc (trình độ, khu vực, từ khóa),
/// phân trang, tải ngầm khi socket báo đổi. Lọc và tìm chữ đều làm ở server. Danh sách nhóm là công khai (khách xem
/// được); chỉ "Của tôi" cần đăng nhập. Không giữ context; ô tìm chữ + cuộn do View giữ, tab đang mở / đăng nhập do
/// View báo qua [syncInputs].
class TeamGroupsTabViewModel extends SafeChangeNotifier {
  TeamGroupsTabViewModel({TeamsRepository? repository}) : _repo = repository ?? const TeamsRepository() {
    _reloader = SocketReloader(
      events: const [
        'chat:thanh-vien-doi',
        'chat:phong-doi',
        'community:noi-dung-doi',
      ],
      onChange: () {
        if (!isDisposed && _active) load(silent: true);
      },
    );
  }

  final TeamsRepository _repo;
  late final SocketReloader _reloader;
  Timer? _debounce;

  // ĐẦU VÀO do View báo
  bool _active = false;
  bool _loggedIn = false;

  // BỘ LỌC
  bool _mine = false;
  String _query = '';
  LevelRange _level = kAllCommunityLevels;
  CommunityArea _area = kNoCommunityArea;

  // DỮ LIỆU (phân trang: cuộn gần cuối thì tải tiếp)
  List<TeamGroup> _teams = const [];
  List<MyTeamItem> _myTeams = const [];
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
  CommunityArea get area => _area;
  List<TeamGroup> get teams => _teams;
  List<MyTeamItem> get myTeams => _myTeams;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get loading => _loading;
  String? get error => _error;
  NetworkErrorKind? get netKind => _netKind;

  /// Đã đăng nhập (có token): "Của tôi" cần tài khoản, View hỏi trước khi chuyển chế độ.
  bool get isLoggedIn => _repo.hasToken;

  /// Danh sách đang xem đã có dòng nào chưa (để biết tải lỗi có nên hiện thẻ lỗi thay cho danh sách).
  bool get currentEmpty => _mine ? _myTeams.isEmpty : _teams.isEmpty;

  /// View báo tab đang mở và trạng thái đăng nhập (gọi ở `initState` và mỗi `didUpdateWidget`). Vừa đăng xuất →
  /// bỏ dữ liệu riêng của tài khoản cũ (nhóm của tôi, vai trò trong từng nhóm), về chế độ khách và tải lại danh
  /// sách công khai. Vừa mở tab, hoặc vừa đăng nhập (vai trò của tôi trong từng nhóm đổi theo tài khoản) → tải lại.
  void syncInputs({required bool active, required bool isLoggedIn}) {
    final wasActive = _active;
    final wasLoggedIn = _loggedIn;
    _active = active;
    _loggedIn = isLoggedIn;
    if (!isLoggedIn && wasLoggedIn) {
      _requestId++;
      _mine = false;
      _teams = const [];
      _myTeams = const [];
      _hasMore = false;
      _nextOffset = 0;
      _loadingMore = false;
      _loading = false;
      _error = null;
      _netKind = null;
      safeNotify();
      if (active) load();
      return;
    }
    if (active && (!wasActive || isLoggedIn != wasLoggedIn)) {
      load(silent: _teams.isNotEmpty || _myTeams.isNotEmpty);
    }
  }

  /// Chữ trong ô tìm đổi: tải lại sau 450ms không gõ thêm (chỉ ở chế độ "Khám phá nhóm").
  void onQueryChanged(String text) {
    _query = text;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!isDisposed && !_mine) load();
    });
  }

  /// Bấm tìm trên bàn phím: tải ngay.
  Future<void> submitSearch() {
    _debounce?.cancel();
    return load();
  }

  void applyFilters({required LevelRange level, required CommunityArea area}) {
    _level = level;
    _area = area;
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

  /// Tải lại từ đầu. [silent]: tải ngầm (không phủ vòng xoay, lỗi kết nối bị bỏ qua nếu đang có dữ liệu).
  Future<void> load({bool silent = false}) async {
    // Danh sách nhóm là công khai (khách xem được); chỉ "Của tôi" mới cần đăng nhập.
    if (_mine && !_repo.hasToken) return;
    final requestId = ++_requestId;
    if (!isDisposed && !silent) {
      _loading = true;
      _error = null;
      _netKind = null;
      safeNotify();
    }
    try {
      if (_mine) {
        final items = await _repo.fetchMyTeams();
        if (isDisposed || requestId != _requestId) return;
        _myTeams = items;
        _loading = false;
        _error = null;
        _netKind = null;
        safeNotify();
      } else {
        final page = await _fetchPage();
        if (isDisposed || requestId != _requestId) return;
        _teams = page.items;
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
      _error = 'Chưa tải được danh sách đội nhóm. Vui lòng thử lại.';
      safeNotify();
    }
  }

  Future<CommunityPage<TeamGroup>> _fetchPage({int offset = 0}) {
    final all = isAllCommunityLevels(_level);
    return _repo.fetchTeams(
      query: _query,
      levelFrom: all ? null : _level.min,
      levelTo: all ? null : _level.max,
      province: _area.province,
      district: _area.district,
      offset: offset,
    );
  }

  /// Cuộn gần cuối danh sách thì tải trang kế (chỉ chế độ "Khám phá nhóm").
  Future<void> loadMore() async {
    if (_mine || _loading || _loadingMore || !_hasMore) return;
    final requestId = _requestId;
    _loadingMore = true;
    safeNotify();
    try {
      final page = await _fetchPage(offset: _nextOffset);
      if (isDisposed || requestId != _requestId) return;
      final known = _teams.map((e) => e.id).toSet();
      _teams = [..._teams, ...page.items.where((e) => !known.contains(e.id))];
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
