import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/features/notifications/data/notifications_repository.dart';
import 'package:badminton_app/shared/unread_notification_source.dart';

/// Số thông báo chưa đọc — MỘT instance dùng chung (huy hiệu ở trang chủ/tài khoản, banner trong AppShell).
/// Thay `NotificationStore` cũ, giữ nguyên hành vi: socket là đường realtime chính; chỉ poll REST 60 giây
/// khi socket mất kết nối để vẫn chạy được khi offline/reconnect.
/// Danh sách thông báo của màn hình do `NotificationListViewModel` giữ.
class NotificationsViewModel extends ChangeNotifier implements UnreadNotificationSource {
  NotificationsViewModel(this._repo);

  final NotificationsRepository _repo;

  static NotificationsViewModel? _instance;

  /// Instance dùng chung. Gọi [setup] trong `main()` trước `runApp`.
  static NotificationsViewModel get instance =>
      _instance ?? (throw StateError('Chưa gọi NotificationsViewModel.setup() trong main().'));

  /// Tạo instance dùng chung và đăng ký làm [UnreadNotificationSource] cho các feature khác.
  static void setup(NotificationsRepository repository) {
    final viewModel = NotificationsViewModel(repository);
    _instance = viewModel;
    UnreadNotificationSource.register(viewModel);
  }

  static const Duration _fallbackInterval = Duration(seconds: 60);

  int _unread = 0;
  int? _lastSeen;
  Timer? _fallbackTimer;
  StreamSubscription<dynamic>? _notificationSub;
  bool _started = false;

  @override
  int get unread => _unread;

  /// Gọi khi có thông báo mới lúc đang mở app (AppShell hiện banner). Socket: mỗi sự kiện báo 1;
  /// poll dự phòng: báo số tăng thêm.
  void Function(int count)? onNewArrived;

  /// Bắt đầu phiên (sau đăng nhập / khôi phục phiên).
  void start() {
    stop();
    if (!_repo.isSignedIn) return;
    _started = true;
    _lastSeen = null;
    _notificationSub = _repo.onNewNotification.listen(_onSocketNotification);
    _repo.realtimeStatus.addListener(_onSocketStatusChanged);
    refresh(); // lấy số chuẩn khi bắt đầu phiên
    _syncFallbackTimer();
  }

  void _onSocketNotification(dynamic payload) {
    if (!_started || !_repo.isSignedIn) return;
    // Sự kiện chỉ phát sau INSERT mới; tăng huy hiệu ngay, REST sẽ đối chiếu khi cần.
    _unread += 1;
    _lastSeen = _unread;
    notifyListeners();
    onNewArrived?.call(1);
  }

  void _onSocketStatusChanged() => _syncFallbackTimer();

  void _syncFallbackTimer() {
    if (!_started) return;
    final disconnected = !_repo.isRealtimeConnected;
    if (disconnected && _fallbackTimer == null) {
      _fallbackTimer = Timer.periodic(_fallbackInterval, (_) => refresh());
      refresh();
    } else if (!disconnected && _fallbackTimer != null) {
      _fallbackTimer?.cancel();
      _fallbackTimer = null;
      refresh(); // đối chiếu lại số thật ngay khi socket kết nối lại
    }
  }

  /// Dừng nghe (thoát app / đăng xuất).
  void stop() {
    _started = false;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _notificationSub?.cancel();
    _notificationSub = null;
    _repo.realtimeStatus.removeListener(_onSocketStatusChanged);
  }

  /// Đăng xuất: dừng nghe và về 0.
  void clear() {
    stop();
    _lastSeen = null;
    if (_unread != 0) {
      _unread = 0;
      notifyListeners();
    }
  }

  /// Hỏi lại số chưa đọc từ máy chủ.
  Future<void> refresh() async {
    if (!_repo.isSignedIn) return;
    try {
      final count = await _repo.fetchUnreadCount();
      final previous = _lastSeen;
      _lastSeen = count;
      if (count != _unread) {
        final increase = previous == null ? 0 : (count - previous).clamp(0, count).toInt();
        _unread = count;
        notifyListeners();
        // Chỉ báo banner khi polling fallback phát hiện thông báo mới; socket đã tự báo.
        if (increase > 0 && !_repo.isRealtimeConnected) onNewArrived?.call(increase);
      }
    } catch (_) {
      // Im lặng: lần poll kế tiếp thử lại.
    }
  }

  /// Màn Thông báo cập nhật số chưa đọc sau khi tải / đánh dấu đã đọc.
  void setUnread(int count) {
    _lastSeen = count;
    if (count != _unread) {
      _unread = count;
      notifyListeners();
    }
  }
}
