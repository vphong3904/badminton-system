import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart';
// TODO(nợ-kiến-trúc): widget shared gọi tĩnh ApiClient (hasToken/resolveFileUrl); nên truyền qua tham số hoặc service ở core/.
import 'package:badminton_app/shared/app_message_box.dart';

/// Cổng "cần đăng nhập" dùng chung cho các chức năng của khách chưa đăng nhập
/// (tham gia nhóm, tạo nhóm, báo cáo, xem nhóm của tôi, lịch đặt...).
///
/// Cách dùng: `if (!await LoginGate.ensure(context)) return;`
///  - Đã đăng nhập → trả true ngay, không hiện gì.
///  - Chưa đăng nhập → hiện hộp thoại "Bạn cần đăng nhập để sử dụng chức năng này" với 2 nút
///    "Đăng nhập" / "Để sau". Chọn "Đăng nhập" thì mở màn đăng nhập/đăng ký; trả true khi đăng nhập
///    thành công, false nếu bấm "Để sau", đóng hộp thoại hoặc thoát màn đăng nhập.
class LoginGate {
  LoginGate._();

  /// `AppShell` gắn vào lúc khởi tạo: mở màn đăng nhập, trả true khi đăng nhập thành công.
  static Future<bool> Function()? openLogin;

  /// Chặn bấm liên tiếp làm hiện nhiều hộp thoại chồng nhau.
  static bool _prompting = false;

  static Future<bool> ensure(BuildContext context, {String? message}) async {
    if (ApiClient.hasToken) return true;
    if (_prompting) return false;

    _prompting = true;
    final bool goLogin;
    try {
      goLogin = await showLoginRequiredDialog(context, message: message);
    } finally {
      _prompting = false;
    }
    if (!goLogin) return false;

    return await openLogin?.call() ?? false;
  }
}

/// Hộp thoại yêu cầu đăng nhập. Trả true nếu khách chọn "Đăng nhập", false nếu "Để sau" / đóng hộp thoại.
/// Dùng chung bộ hộp thông báo của app nên đúng màu theme (xanh nhạt + trắng, nút chính xanh lá).
Future<bool> showLoginRequiredDialog(
  BuildContext context, {
  String? message,
}) async {
  final result = await showAppMessageBox<bool>(
    context,
    kind: MessageKind.info,
    icon: Icons.lock_outline_rounded,
    title: 'Bạn cần đăng nhập để sử dụng chức năng này',
    message: message ?? 'Đăng nhập hoặc tạo tài khoản để tiếp tục nhé.',
    actions: const [
      MessageAction<bool>(
        label: 'Đăng nhập',
        value: true,
        icon: Icons.login_rounded,
      ),
      MessageAction<bool>(
        label: 'Để sau',
        value: false,
        style: MessageActionStyle.secondary,
      ),
    ],
  );
  return result == true;
}
