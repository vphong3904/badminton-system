import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/utils/validators.dart';
import 'package:badminton_app/features/auth/data/auth_repository.dart';
import 'package:badminton_app/features/auth/model/auth_model.dart';

/// Kết quả một lần bấm "ĐĂNG KÝ" ([RegisterViewModel.submit]).
class RegisterOutcome {
  /// Có giá trị khi đăng ký thành công (View đóng màn và trả về giá trị này).
  final AuthResult? result;

  /// Máy chủ báo trùng email: View chạy lại `Form.validate()` để lỗi hiện ngay dưới ô email.
  final bool emailRejected;

  const RegisterOutcome({this.result, this.emailRejected = false});

  bool get success => result != null;
}

/// State + logic của màn Đăng ký: chọn giới tính, đồng ý điều khoản, độ mạnh mật khẩu, kiểm đầu vào
/// của email (kể cả email đã báo trùng) và gọi đăng ký.
///
/// Không dùng `BuildContext`/`material`: kiểm đầu vào từng ô (`Form.validate`), đóng màn và chuyển
/// sang đăng nhập do View đảm nhiệm.
class RegisterViewModel extends ChangeNotifier {
  RegisterViewModel({AuthRepository? repository}) : _repo = repository ?? const AuthRepository();

  static const String emailTaken = 'Email này đã được đăng ký. Hãy đăng nhập hoặc dùng email khác.';

  final AuthRepository _repo;
  bool _disposed = false;

  bool _hidePassword = true;
  bool _hideConfirm = true;
  bool _submitting = false;
  bool _agreedTerms = false;
  String? _gender; // 'male' | 'female', bắt buộc chọn
  String? _errorMessage;
  int _passwordStrength = 0;

  // Lỗi do backend báo (trùng email) hiển thị ngay dưới ô tương ứng.
  String? _emailServerError;

  // Email đã bị báo trùng trong phiên này: nhập lại đúng giá trị đó thì báo luôn, không gửi lên máy chủ nữa.
  final Set<String> _takenEmails = {};

  bool get hidePassword => _hidePassword;
  bool get hideConfirm => _hideConfirm;
  bool get submitting => _submitting;
  bool get agreedTerms => _agreedTerms;
  String? get gender => _gender;
  String? get errorMessage => _errorMessage;

  /// 0 = chưa nhập · 1 = yếu · 2 = trung bình · 3 = mạnh (chỉ để hiển thị thanh gợi ý).
  int get passwordStrength => _passwordStrength;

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

  void toggleConfirmVisibility() {
    _hideConfirm = !_hideConfirm;
    _notify();
  }

  void setGender(String? value) {
    _gender = value;
    _errorMessage = null;
    _notify();
  }

  void setAgreedTerms(bool value) {
    _agreedTerms = value;
    _errorMessage = null;
    _notify();
  }

  /// Người dùng gõ mật khẩu: cập nhật thanh độ mạnh.
  void onPasswordChanged(String text) {
    _passwordStrength = Validators.passwordStrength(text);
    _notify();
  }

  /// Người dùng sửa ô email: bỏ lỗi do máy chủ báo ở ô đó.
  void clearEmailServerError() {
    if (_emailServerError == null) return;
    _emailServerError = null;
    _notify();
  }

  /// Kiểm ô email: luật cơ bản, rồi email đã báo trùng, rồi lỗi máy chủ đang hiện.
  String? validateEmail(String? value) {
    final basic = Validators.email(value);
    if (basic != null) return basic;
    if (_takenEmails.contains((value ?? '').trim().toLowerCase())) return emailTaken;
    return _emailServerError;
  }

  /// Gửi đăng ký; gọi sau khi `Form` đã hợp lệ.
  Future<RegisterOutcome> submit({
    required String fullName,
    required String phone,
    required String email,
    required String password,
  }) async {
    if (_submitting) return const RegisterOutcome();

    if (!_agreedTerms) {
      _errorMessage = 'Vui lòng đồng ý Điều khoản và Chính sách bảo mật.';
      _notify();
      return const RegisterOutcome();
    }
    final gender = _gender;
    if (gender == null) {
      _errorMessage = Validators.gender(null);
      _notify();
      return const RegisterOutcome();
    }

    _submitting = true;
    _errorMessage = null;
    _notify();

    try {
      final session = await _repo.register(
        fullName: fullName,
        phone: phone,
        email: email.trim().toLowerCase(),
        password: password,
        gender: gender,
      );
      return RegisterOutcome(
        result: AuthResult(email: session.email, fullName: session.fullName, phone: session.phone),
      );
    } on ApiException catch (error) {
      return _fromServerError(error, email);
    } catch (_) {
      _errorMessage = 'Không thể xử lý yêu cầu. Vui lòng thử lại.';
      return const RegisterOutcome();
    } finally {
      _submitting = false;
      _notify();
    }
  }

  void _markEmailTaken(String email) {
    _takenEmails.add(email.trim().toLowerCase());
    _emailServerError = emailTaken;
  }

  RegisterOutcome _fromServerError(ApiException error, String email) {
    String? formMessage;

    if (error.code == 'EMAIL_EXISTS') {
      _markEmailTaken(email);
    } else if (error.isConflict) {
      // Máy chủ cũ chưa có mã lỗi riêng: nhận biết theo nội dung.
      if (error.message.contains('Email')) {
        _markEmailTaken(email);
      } else {
        formMessage = error.message;
      }
    } else if (error.isForbidden && error.message.contains('khóa')) {
      formMessage = 'Tài khoản đã bị khóa. Vui lòng liên hệ hỗ trợ.';
    } else if (error.isForbidden && error.message.contains('nền tảng')) {
      formMessage = 'Tài khoản này dùng cho trang quản lý, không đăng nhập được trên ứng dụng.';
    } else {
      formMessage = error.message;
    }

    _errorMessage = formMessage;
    return RegisterOutcome(emailRejected: _emailServerError != null);
  }
}
