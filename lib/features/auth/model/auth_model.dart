/// Kết quả trả về từ màn đăng nhập/đăng ký (dùng để chào người dùng và cập nhật `AppShell`).
/// Phiên đăng nhập đầy đủ (`AuthSession`) nằm ở `core/session/`.
class AuthResult {
  final String email;
  final String fullName;
  final String phone;

  const AuthResult({
    required this.email,
    required this.fullName,
    required this.phone,
  });
}
