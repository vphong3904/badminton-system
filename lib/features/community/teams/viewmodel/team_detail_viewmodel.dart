import 'dart:async';

import 'package:badminton_app/core/network/api_client.dart' show ApiException, NetworkErrorKind;
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/data/community_repository.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/teams/data/teams_repository.dart';
import 'package:badminton_app/features/community/teams/model/team_action_model.dart';

/// State + logic của màn Chi tiết đội nhóm: tải chi tiết, nghe socket (thành viên đổi / phòng đổi / nội dung bị
/// gỡ), xin tham gia / hủy yêu cầu / rời nhóm, trưởng nhóm duyệt - từ chối yêu cầu, xóa thành viên, chuyển quyền,
/// giải tán. Không giữ context: toast, hộp xác nhận, đăng nhập, điều hướng do View làm theo kết quả
/// ([TeamActionResult], [TeamJoinResult]).
class TeamDetailViewModel extends SafeChangeNotifier {
  TeamDetailViewModel({
    required this.teamId,
    TeamsRepository? repository,
    CommunityRepository? communityRepository,
  })  : _repo = repository ?? const TeamsRepository(),
        _community = communityRepository ?? const CommunityRepository() {
    final socket = SocketService.instance;
    _subscriptions.add(socket.on('chat:thanh-vien-doi').listen((raw) {
      if (raw is Map && !isDisposed && communityInt(raw['maPhong']) == roomId) load();
    }));
    _subscriptions.add(socket.on('chat:phong-doi').listen((raw) {
      if (raw is Map && !isDisposed && communityInt(raw['maPhong']) == roomId) {
        if (raw['daGo'] == true) {
          _markRemoved();
        } else {
          load();
        }
      }
    }));
    _subscriptions.add(socket.on('community:noi-dung-doi').listen((raw) {
      if (raw is Map &&
          !isDisposed &&
          communityStr(raw['loaiDoiTuong']) == 'team' &&
          communityInt(raw['maDoiTuong']) == teamId &&
          {'hidden', 'removed'}.contains(communityStr(raw['trangThai']))) {
        _markRemoved();
      }
    }));
    load();
  }

  final int teamId;
  final TeamsRepository _repo;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  Map<String, dynamic>? _data;
  int? _myId;
  String? _loadError;

  /// Lần tải đầu lỗi kết nối: thẻ lỗi + banner đỏ đáy (không lưu offline, Q14).
  NetworkErrorKind? _loadNetKind;
  bool _loading = true;
  bool _busy = false;
  final CommunityRepository _community;
  bool _reported = false;
  bool _requestPending = false;

  Map<String, dynamic>? get data => _data;
  int? get myId => _myId;
  String? get loadError => _loadError;
  NetworkErrorKind? get loadNetKind => _loadNetKind;
  bool get loading => _loading;
  bool get busy => _busy;
  bool get reported => _reported;

  /// Đã gửi yêu cầu tham gia (nhóm cần duyệt) trong lần mở màn này.
  bool get requestPending => _requestPending;

  /// Đã đăng nhập (có token): khách chưa đăng nhập bấm tham gia / báo cáo thì View hiện thông báo đăng nhập.
  bool get isLoggedIn => _repo.hasToken;

  // DẪN XUẤT TỪ DỮ LIỆU (chỉ gọi khi [data] khác null)

  /// Mã phòng chat của nhóm; 0 khi chưa có dữ liệu (không khớp phòng nào).
  int get roomId => communityInt(_data?['maPhong']);

  String get name => communityStr(_data?['tenNhom']);

  String get description => communityStr(_data?['moTa']).trim();

  String get rules => communityStr(_data?['noiQuy']).trim();

  String get avatarRaw => communityStr(_data?['anhDaiDien']);

  bool get approval => communityStr(_data?['cheDoThamGia']) == 'approval';

  /// Trạng thái của tôi trong nhóm (`removed` = đã bị xóa khỏi nhóm, không được xin lại).
  String get myMembershipStatus => communityStr(_data?['trangThaiThanhVien']);

  bool get isLeader => _myId != null && _myId == communityInt(_data?['maTruongNhom']);

  List<Map<String, dynamic>> get members => _listOf('thanhVien');

  List<Map<String, dynamic>> get pendingRequests => _listOf('yeuCauChoDuyet');

  bool get isMember => members.any((m) => communityInt(m['maNguoiDung']) == _myId);

  List<Map<String, dynamic>> _listOf(String key) =>
      (_data?[key] as List? ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();

  // TẢI

  void _markRemoved() {
    _data = null;
    _loadError = 'Nội dung đã bị gỡ.';
    safeNotify();
  }

  /// Nút Thử lại / kéo xuống khi lần tải đầu lỗi kết nối (G11.I11).
  Future<void> retryLoad() async {
    _loading = true;
    _loadNetKind = null;
    safeNotify();
    await load();
  }

  Future<void> load() async {
    try {
      final data = await _repo.fetchTeam(teamId);
      if (isDisposed) return;
      _data = data;
      _myId = CurrentSession.current?.userId; // G18.D1: phiên của tab/app hiện tại
      _loadError = null;
      _loadNetKind = null;
    } on ApiException catch (e) {
      if (!isDisposed) {
        _loadNetKind = e.isConnectionError ? e.networkKind : null;
        _loadError = e.isNotFound ? 'Nội dung đã bị gỡ hoặc không còn hiển thị.' : e.message;
        if (e.isNotFound) _data = null;
      }
    }
    if (!isDisposed) {
      _loading = false;
      safeNotify();
    }
  }

  // HÀNH ĐỘNG

  /// Chạy một hành động: bận → gọi API → [onSuccess] (View hiện toast) → tải lại → hết bận.
  Future<TeamActionResult> _run(Future<void> Function() action, {void Function()? onSuccess}) async {
    _busy = true;
    safeNotify();
    ApiException? error;
    try {
      await action();
      onSuccess?.call();
      await load();
    } on ApiException catch (e) {
      error = e;
    }
    _busy = false;
    safeNotify();
    return TeamActionResult(error);
  }

  /// Xin tham gia. Nhóm cần duyệt → yêu cầu chờ ([TeamJoinResult.pending]); nhóm tự do → vào ngay rồi tải lại.
  /// [onSuccess] (View hiện toast) chạy trước lúc tải lại. Lỗi "đã gửi yêu cầu" → coi như đang chờ duyệt.
  Future<TeamJoinResult> join({void Function(bool pending)? onSuccess}) async {
    _busy = true;
    safeNotify();
    var pending = false;
    ApiException? error;
    try {
      final result = await _repo.joinTeam(teamId);
      pending = communityStr(result['trangThai']) == 'pending';
      if (pending) _requestPending = true;
      onSuccess?.call(pending);
      if (!pending) await load();
    } on ApiException catch (e) {
      error = e;
      if (e.message.toLowerCase().contains('đã gửi yêu cầu')) _requestPending = true;
    }
    _busy = false;
    safeNotify();
    return TeamJoinResult(error: error, pending: pending);
  }

  /// Hủy yêu cầu tham gia đã gửi. Như bản cũ: sau khi chạy xong (kể cả lỗi) nút trở về "Gửi yêu cầu".
  Future<TeamActionResult> cancelRequest() async {
    final result = await _run(() => _repo.cancelTeamRequest(teamId));
    _requestPending = false;
    safeNotify();
    return result;
  }

  Future<TeamActionResult> leave() => _run(() => _repo.leaveTeam(teamId));

  Future<TeamActionResult> disband() => _run(() => _repo.disbandTeam(teamId));

  Future<TeamActionResult> removeMember(int userId) => _run(() => _repo.removeTeamMember(teamId, userId));

  Future<TeamActionResult> transferLeader(int userId) => _run(() => _repo.transferTeam(teamId, userId));

  Future<TeamActionResult> approveRequest(int requestId, {void Function()? onSuccess}) =>
      _run(() => _repo.approveTeamRequest(teamId, requestId), onSuccess: onSuccess);

  Future<TeamActionResult> rejectRequest(int requestId) => _run(() => _repo.rejectTeamRequest(teamId, requestId));

  /// Người dùng đã gửi báo cáo nhóm này: khóa nút báo cáo.
  /// Gửi báo cáo nhóm này (View đưa hàm này cho `reportContent`); lỗi ném `ApiException`.
  Future<void> submitReport(String reason, String? note) =>
      _community.report(type: 'team', targetId: teamId, reason: reason, note: note);

  void markReported() {
    _reported = true;
    safeNotify();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    super.dispose();
  }
}
