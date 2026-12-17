import 'package:flutter/material.dart';
import 'package:badminton_app/features/auth/model/auth_model.dart';
import 'package:badminton_app/features/auth/view/screens/login_screen.dart';
import 'package:badminton_app/features/auth/view/screens/register_screen.dart';

/// Màn đăng nhập/đăng ký yêu cầu chuyển sang màn kia.
enum AuthSwitch { toLogin, toRegister }

/// Mở màn đăng nhập (hoặc đăng ký nếu [initialRegister]).
/// Trả về [AuthResult] khi thành công, null nếu người dùng đóng màn.
Future<AuthResult?> showAuthPage({
  required BuildContext context,
  bool initialRegister = false,
}) async {
  var register = initialRegister;
  while (true) {
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        fullscreenDialog: true,
        builder: (_) =>
            register ? const RegisterScreen() : const LoginScreen(),
      ),
    );
    if (result is AuthResult) return result;
    if (result == AuthSwitch.toRegister) {
      register = true;
    } else if (result == AuthSwitch.toLogin) {
      register = false;
    } else {
      return null;
    }
    if (!context.mounted) return null;
  }
}
