import 'dart:async';

import 'package:badminton_app/core/network/api_client.dart' show ApiException, NetworkErrorKind;
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/data/community_repository.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/posts/data/player_posts_repository.dart';
import 'package:badminton_app/features/community/posts/model/player_post_action_model.dart';

/// State + logic của màn Chi tiết bài tìm đồng đội: tải chi tiết, nghe socket (phòng đổi / nội dung bị gỡ /
/// thành viên đổi), tham gia / rời / đóng tuyển / mở lại / xóa bài / xóa thành viên. Không giữ context:
/// toast, hộp xác nhận, điều hướng do View làm theo kết quả ([PostActionResult]).
class PlayerPostDetailViewModel extends SafeChangeNotifier {
  PlayerPostDetailViewModel({
    required this.postId,
    PlayerPostsRepository? repository,
    CommunityRepository? communityRepository,
  })  : _repo = repository ?? const PlayerPostsRepository(),
        _community = communityRepository ?? const CommunityRepository() {
    final socket = SocketService.instance;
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
          communityStr(raw['loaiDoiTuong']) == 'player_post' &&
          communityInt(raw['maDoiTuong']) == postId &&
          {'hidden', 'removed'}.contains(communityStr(raw['trangThai']))) {
        _markRemoved();
      }
    }));
    _subscriptions.add(socket.on('chat:thanh-vien-doi').listen((raw) {
      if (raw is Map && !isDisposed && communityInt(raw['maPhong']) == roomId) load();
    }));
    load();
  }

  final int postId;
  final PlayerPostsRepository _repo;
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

  Map<String, dynamic>? get data => _data;
  int? get myId => _myId;
  String? get loadError => _loadError;
  NetworkErrorKind? get loadNetKind => _loadNetKind;
  bool get loading => _loading;
  bool get busy => _busy;
  bool get reported => _reported;

  // DẪN XUẤT TỪ DỮ LIỆU (chỉ gọi khi [data] khác null)

  /// Mã phòng chat của bài; 0 khi chưa có dữ liệu (không khớp phòng nào).
  int get roomId => communityInt(_data?['maPhong']);

  String get title => communityStr(_data?['tieuDe']);

  String get status => communityStr(_data?['trangThai']);

  bool get isRemoved => status == 'removed' || status == 'hidden';

  bool get isOwner => _myId != null && _myId == communityInt(_data?['maNguoiTao']);

  List<Map<String, dynamic>> get members => (_data?['thanhVien'] as List? ?? const [])
      .whereType<Map>()
      .map((e) => e.cast<String, dynamic>())
      .toList();

  bool get isMember => members.any((m) => communityInt(m['maNguoiDung']) == _myId);

  Map<String, dynamic>? get host => members.where((m) => communityStr(m['vaiTro']) == 'owner').firstOrNull;

  String get hostName => communityStr(host?['hoTen']);

  String get description => communityStr(_data?['moTa']).trim();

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
      final data = await _repo.fetchPost(postId);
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
  Future<PostActionResult> _run(Future<void> Function() action, {void Function()? onSuccess}) async {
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
    return PostActionResult(error);
  }

  Future<PostActionResult> join({void Function()? onSuccess}) =>
      _run(() => _repo.joinPost(postId), onSuccess: onSuccess);

  Future<PostActionResult> leave() => _run(() => _repo.leavePost(postId));

  Future<PostActionResult> closeRecruiting() => _run(() => _repo.closePost(postId));

  Future<PostActionResult> reopen() => _run(() => _repo.reopenPost(postId));

  Future<PostActionResult> cancelPost() => _run(() => _repo.cancelPost(postId));

  Future<PostActionResult> removeMember(int userId) => _run(() => _repo.removePostMember(postId, userId));

  /// Người dùng đã gửi báo cáo bài này: khóa nút báo cáo.
  /// Gửi báo cáo bài này (View đưa hàm này cho `reportContent`); lỗi ném `ApiException`.
  Future<void> submitReport(String reason, String? note) =>
      _community.report(type: 'player_post', targetId: postId, reason: reason, note: note);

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
