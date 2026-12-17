import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/auth/data/auth_repository.dart';
import 'package:badminton_app/features/auth/model/auth_model.dart';

/// Kết quả một lần bấm "ĐĂNG NHẬP" ([LoginViewModel.submit]).
class LoginOutcome {
  /// Có giá trị khi đăng nhập thành công (View đóng màn và trả về giá trị này).
  final AuthResult? result;

  /// Sai mật khẩu (401): View xóa ô mật khẩu.
  final bool clearPassword;

  const LoginOutcome({this.result, this.clearPassword = false});

  bool get success => result != null;
}

/// State + logic của màn Đăng nhập: trạng thái gửi, ẩn/hiện mật khẩu, thông báo lỗi theo
/// `docs/agent/features/auth/rules.md`, và khóa nút 30 giây khi sai 5 lần liên tiếp.
///
/// Không dùng `BuildContext`/`material`: kiểm đầu vào của ô nhập (`Form.validate`), đóng màn và
/// chuyển sang đăng ký do View đảm nhiệm.
class LoginViewModel extends ChangeNotifier {
  LoginViewModel({AuthRepository? repository}) : _repo = repository ?? const AuthRepository();

  final AuthRepository _repo;
  bool _disposed = false;

  bool _hidePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  // Đăng nhập sai liên tiếp: sai 5 lần thì khoá nút 30 giây.
  int _failedLogins = 0;
  DateTime? _lockedUntil;

  bool get hidePassword => _hidePassword;
  bool get submitting => _submitting;
  String? get errorMessage => _errorMessage;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void togglePasswordVisibility() {
    _hidePassword = !_hidePassword;
    _notify();
  }

  /// Đang bị khóa do sai nhiều lần: hiện "đợi N giây" và trả true (View dừng, không gửi).
  bool rejectIfLocked() {
    final lockedUntil = _lockedUntil;
    if (lockedUntil != null && DateTime.now().isBefore(lockedUntil)) {
      final left = lockedUntil.difference(DateTime.now()).inSeconds + 1;
      _errorMessage = 'Bạn thử quá nhiều lần. Vui lòng đợi $left giây.';
      _notify();
      return true;
    }
    return false;
  }

  /// Gửi đăng nhập. [account] là email đã trim; gọi sau khi `Form` đã hợp lệ.
  Future<LoginOutcome> submit({required String account, required String password}) async {
    if (_submitting) return const LoginOutcome();

    _submitting = true;
    _errorMessage = null;
    _notify();

    try {
      final session = await _repo.login(account.trim().toLowerCase(), password);
      _failedLogins = 0;
      return LoginOutcome(
        result: AuthResult(email: session.email, fullName: session.fullName, phone: session.phone),
      );
    } on ApiException catch (error) {
      return _fromServerError(error);
    } catch (_) {
      _errorMessage = 'Không thể xử lý yêu cầu. Vui lòng thử lại.';
      return const LoginOutcome();
    } finally {
      _submitting = false;
      _notify();
    }
  }

  LoginOutcome _fromServerError(ApiException error) {
    var clearPassword = false;
    String message;

    if (error.isUnauthorized) {
      _failedLogins++;
      if (_failedLogins >= 5) {
        _failedLogins = 0;
        _lockedUntil = DateTime.now().add(const Duration(seconds: 30));
      }
      message = error.message;
      clearPassword = true;
    } else if (error.isForbidden && error.message.contains('khóa')) {
      message = 'Tài khoản đã bị khóa. Vui lòng liên hệ hỗ trợ.';
    } else if (error.isForbidden && error.message.contains('nền tảng')) {
      message = 'Tài khoản này dùng cho trang quản lý, không đăng nhập được trên ứng dụng.';
    } else {
      message = error.message;
    }

    _errorMessage = message;
    return LoginOutcome(clearPassword: clearPassword);
  }
}
