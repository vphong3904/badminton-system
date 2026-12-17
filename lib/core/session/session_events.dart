import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/session/auth_session.dart';

/// Sự kiện "vừa đăng nhập / đăng ký thành công" (R5.3).
///
/// Feature `auth` chỉ phát sự kiện; việc khởi động những thứ phụ thuộc đăng nhập (tải lịch đặt, nạp sân yêu
/// thích, bật thông báo, nối socket, service chạy ngầm) do nơi sở hữu đăng ký lắng nghe (hiện ở `AppShell` trong
/// `main.dart`). Nhờ vậy `auth` không import `notifications`/`favorites`.
class SessionEvents {
  SessionEvents._();

  static final List<void Function(AuthSession session)> _signedIn = [];

  /// Đăng ký nghe sự kiện đăng nhập thành công. Trả về hàm hủy đăng ký (gọi trong `dispose`).
  static void Function() addSignedInListener(void Function(AuthSession session) listener) {
    _signedIn.add(listener);
    return () => _signedIn.remove(listener);
  }

  /// Phát sự kiện đăng nhập thành công. Lỗi của một listener không làm hỏng việc đăng nhập
  /// (phiên đã được lưu) và không chặn các listener còn lại.
  static void notifySignedIn(AuthSession session) {
    for (final listener in List.of(_signedIn)) {
      try {
        listener(session);
      } catch (error, stack) {
        debugPrint('SessionEvents: listener đăng nhập lỗi: $error\n$stack');
      }
    }
  }
}
