import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/session/auth_session.dart';
import 'package:badminton_app/core/storage/session_storage.dart';

/// Phiên đăng nhập hiện tại, dùng chung cho mọi feature (trước đây là `AuthApi.current` / `AuthApi.sessionNotifier`).
///
/// Chỉ **giữ** phiên và phát thay đổi. Việc đăng nhập/đăng xuất (token, xóa bản lưu) do `AuthRepository`
/// làm; sửa hồ sơ/ảnh đại diện do `ProfileRepository` làm — cả hai ghi phiên mới qua [set].
class CurrentSession {
  CurrentSession._();

  static AuthSession? _current;

  /// Phát ra mỗi khi phiên đổi (đăng nhập, sửa hồ sơ, đổi ảnh đại diện...) để các màn đang mở
  /// (vd đầu Trang chủ, màn Tài khoản) tự cập nhật.
  static final ValueNotifier<AuthSession?> notifier = ValueNotifier<AuthSession?>(null);

  /// Phiên đăng nhập hiện tại (null nếu chưa đăng nhập).
  static AuthSession? get current => _current;

  /// Đã đăng nhập (có phiên với email không rỗng — cùng quy tắc `AppShell` dùng trước đây).
  static bool get isLoggedIn {
    final email = _current?.email;
    return email != null && email.isNotEmpty;
  }

  /// Mã người dùng đang đăng nhập (null nếu chưa).
  static int? get userId => _current?.userId;

  /// Đặt phiên mới. [persist] = true (mặc định) thì ghi lại vào [SessionStorage] để mở lại app vẫn còn
  /// đăng nhập; khôi phục phiên đã lưu thì truyền false (không cần ghi lại chính bản vừa đọc).
  static void set(AuthSession? session, {bool persist = true}) {
    _current = session;
    notifier.value = session;
    if (persist && session != null) SessionStorage.save(session);
  }
}
