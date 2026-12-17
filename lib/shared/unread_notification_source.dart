import 'package:flutter/foundation.dart';

/// Nguồn "số thông báo chưa đọc" dùng chung cho huy hiệu ở trang chủ và tài khoản. Là giao diện thuần:
/// feature `notifications` cài đặt (`NotificationsViewModel`) và đăng ký ở `main()`, các feature khác chỉ
/// biết giao diện này nên không phải import feature `notifications`.
abstract class UnreadNotificationSource implements Listenable {
  static UnreadNotificationSource? _current;

  /// Nguồn đang dùng. Gọi [register] (qua `NotificationsViewModel.setup`) trong `main()` trước `runApp`.
  static UnreadNotificationSource get current =>
      _current ??
      (throw StateError('UnreadNotificationSource chưa được đăng ký. Gọi NotificationsViewModel.setup() trong main().'));

  static void register(UnreadNotificationSource source) => _current = source;

  /// Số thông báo chưa đọc (0 nếu chưa đăng nhập).
  int get unread;
}
