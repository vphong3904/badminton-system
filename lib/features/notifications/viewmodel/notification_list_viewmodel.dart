import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/notifications/data/notifications_repository.dart';
import 'package:badminton_app/features/notifications/model/notification_model.dart';
import 'package:badminton_app/features/notifications/viewmodel/notifications_viewmodel.dart';
import 'package:badminton_app/shared/court_move_actions.dart';

enum MoveActionStatus { success, connectionError, failed }

/// Kết quả đồng ý / từ chối chuyển sân để View hiện hộp thoại.
class MoveActionResult {
  final MoveActionStatus status;

  /// Lỗi gốc khi mất kết nối (đưa cho `handleNetworkError`).
  final Object? error;

  /// Nội dung lỗi hiển thị khi [status] = failed.
  final String? message;

  /// Kết quả từ chối chuyển sân khi thành công.
  final CourtMoveRejectResult? reject;

  const MoveActionResult(this.status, {this.error, this.message, this.reject});
}

/// State + logic của màn Thông báo: danh sách, đánh dấu đã đọc, đồng ý/từ chối chuyển sân.
/// Tạo trong `initState` của màn hình, `dispose()` khi đóng. Số chưa đọc dùng chung nằm ở [NotificationsViewModel].
/// Không dùng `BuildContext`: View tự hiện hộp thoại và điều hướng.
class NotificationListViewModel extends ChangeNotifier {
  NotificationListViewModel({NotificationsRepository? repository, NotificationsViewModel? unread})
      : _repo = repository ?? const NotificationsRepository(),
        _unread = unread ?? NotificationsViewModel.instance;

  final NotificationsRepository _repo;
  final NotificationsViewModel _unread;

  List<AppNotification> _items = const [];
  bool _loading = true;
  String? _error;
  NetworkErrorKind? _netKind;
  StreamSubscription<dynamic>? _newNotificationSub;
  bool _disposed = false;

  // "Từ chối chuyển sân" (G9.M3): mã đơn đang gửi yêu cầu, và các đơn không còn từ chối được (đã từ chối / đã tới giờ).
  int? _rejectingId;
  final Set<int> _movedHandled = {};
  final Set<int> _notRejectableMoved = {};

  List<AppNotification> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  NetworkErrorKind? get netKind => _netKind;
  int? get rejectingId => _rejectingId;
  bool get hasUnread => _items.any((n) => !n.read);
  bool get isSignedIn => _repo.isSignedIn;

  /// Thời gian chủ sân có để hoàn tiền khi khách từ chối chuyển sân (dùng trong lời nhắc).
  String get ownerRefundWindow => CourtMoveActions.current.ownerRefundWindow;

  /// Gọi trong `initState`: nghe thông báo mới (tải lại danh sách) và tải lần đầu.
  void start() {
    _newNotificationSub = _repo.onNewNotification.listen((_) => load());
    load();
  }

  @override
  void dispose() {
    _disposed = true;
    _newNotificationSub?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (!_repo.isSignedIn) {
      _loading = false;
      _error = 'Vui lòng đăng nhập để xem thông báo.';
      _notify();
      return;
    }
    _loading = _items.isEmpty;
    _error = null;
    _netKind = null;
    _notify();
    try {
      final result = await _repo.fetchPage();
      // Đối chiếu quyền từ chối với danh sách đơn mới nhất; không hiện nút cũ khi đã quá hạn/đã xử lý.
      try {
        final closed = await CourtMoveActions.current.loadClosedMoveIds();
        _notRejectableMoved
          ..clear()
          ..addAll(closed);
      } catch (_) {
        // Nếu tải danh sách đơn lỗi, backend vẫn kiểm tra lại khi khách bấm.
      }
      if (_disposed) return;
      _unread.setUnread(result.unread);
      _items = result.items;
      _loading = false;
      _notify();
    } on ApiException catch (e) {
      if (_disposed) return;
      _loading = false;
      _error = e.message;
      _netKind = e.isConnectionError ? e.networkKind : null;
      _notify();
    } catch (_) {
      if (_disposed) return;
      _loading = false;
      _error = 'Không tải được thông báo. Vui lòng thử lại.';
      _notify();
    }
  }

  Future<void> markAllRead() async {
    if (_items.every((n) => n.read)) return;
    try {
      await _repo.markAllRead();
    } catch (_) {
      return; // im lặng, lần mở sau sẽ thử lại
    }
    if (_disposed) return;
    _unread.setUnread(0);
    _items = [for (final n in _items) n.copyWith(read: true)];
    _notify();
  }

  /// Đánh dấu một thông báo đã đọc (cập nhật giao diện ngay, lỗi mạng không chặn người dùng).
  Future<void> markRead(AppNotification n) async {
    if (n.read) return;
    _items = [for (final x in _items) x.id == n.id ? x.copyWith(read: true) : x];
    _notify();
    _unread.setUnread(_items.where((x) => !x.read).length);
    try {
      await _repo.markRead(n.id);
    } catch (_) {
      // Không chặn người dùng nếu đánh dấu đã đọc lỗi.
    }
  }

  /// Thông báo `booking_moved` (chủ sân đã chuyển sân cho đơn của khách): hiện nút từ chối khi còn từ chối được.
  bool canRejectMove(AppNotification n) =>
      n.type == 'booking_moved' &&
      n.refType == 'booking' &&
      n.refId != null &&
      !_movedHandled.contains(n.refId) &&
      !_notRejectableMoved.contains(n.refId);

  /// Khách đồng ý chuyển sân (G9.H): chốt, ẩn cả hai nút. Trả null nếu bỏ qua (đang xử lý / thiếu mã đơn).
  Future<MoveActionResult?> acceptMove(AppNotification n) async {
    final bookingId = n.refId;
    if (bookingId == null || _rejectingId != null) return null;
    _rejectingId = bookingId;
    _notify();
    try {
      await CourtMoveActions.current.accept(bookingId);
      _rejectingId = null;
      _movedHandled.add(bookingId);
      _notify();
      return const MoveActionResult(MoveActionStatus.success);
    } on ApiException catch (error) {
      _rejectingId = null;
      if (error.isConnectionError) {
        _notify();
        return MoveActionResult(MoveActionStatus.connectionError, error: error);
      }
      if (error.code == 'BOOKING_NOT_MOVED' || error.code == 'BOOKING_STARTED' || error.code == 'MOVE_ALREADY_ACCEPTED') {
        _movedHandled.add(bookingId);
      }
      _notify();
      return MoveActionResult(MoveActionStatus.failed, message: error.message);
    } catch (_) {
      _rejectingId = null;
      _notify();
      return const MoveActionResult(MoveActionStatus.failed, message: 'Vui lòng thử lại.');
    }
  }

  /// Khách không đồng ý chuyển sân (G9.E6): huỷ các buổi đã bị chuyển + hoàn 100% ngay, không áp chính sách 24h/12h.
  /// View đã hỏi xác nhận trước khi gọi. Backend quyết định được/không (giờ máy chủ).
  Future<MoveActionResult?> rejectMove(AppNotification n) async {
    final bookingId = n.refId;
    if (bookingId == null || _rejectingId != null) return null;
    _rejectingId = bookingId;
    _notify();
    try {
      final result = await CourtMoveActions.current.reject(bookingId);
      _rejectingId = null;
      _movedHandled.add(bookingId);
      _notify();
      return MoveActionResult(MoveActionStatus.success, reject: result);
    } on ApiException catch (error) {
      _rejectingId = null;
      if (error.isConnectionError) {
        _notify();
        return MoveActionResult(MoveActionStatus.connectionError, error: error);
      }
      // Đơn chưa bị chuyển / đã tới giờ chơi: không từ chối được nữa → ẩn nút.
      if (error.code == 'BOOKING_NOT_MOVED' || error.code == 'BOOKING_STARTED') _movedHandled.add(bookingId);
      _notify();
      return MoveActionResult(MoveActionStatus.failed, message: error.message);
    } catch (_) {
      _rejectingId = null;
      _notify();
      return const MoveActionResult(MoveActionStatus.failed, message: 'Vui lòng thử lại.');
    }
  }
}
