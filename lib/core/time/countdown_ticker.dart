import 'dart:async';

import 'package:flutter/foundation.dart';

/// G11.J8.7: MỘT bộ đếm giây dùng chung cho mọi thẻ đếm ngược (không mỗi thẻ một `Timer`).
///
/// Widget gọi [acquire] khi xuất hiện và [release] khi biến mất; `Timer` chỉ chạy khi còn ít nhất một widget dùng.
/// Mỗi nhịp tăng [tick]; widget nghe [tick] rồi tự tính số giây còn lại từ giờ máy chủ (`ServerClock`).
class CountdownTicker {
  CountdownTicker._();

  static final ValueNotifier<int> tick = ValueNotifier<int>(0);
  static Timer? _timer;
  static int _users = 0;

  static void acquire() {
    _users++;
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => tick.value++);
  }

  static void release() {
    if (_users > 0) _users--;
    if (_users == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }
}
