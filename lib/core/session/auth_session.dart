/// Thông tin phiên đăng nhập của khách hàng (dữ liệu thuần, không chứa logic màn hình).
///
/// Nằm ở `core/` vì nhiều feature (booking, payment, community, venue_detail, home...) cùng cần biết
/// "người dùng hiện tại" và `core/storage/session_storage.dart` lưu/nạp nó.
class AuthSession {
  final String token;
  final int userId;
  final String fullName;
  final String email;
  final String phone;

  /// Đường dẫn ảnh đại diện trên máy chủ (`/tep-tai-len/avatar/...`); null/ảnh mặc định = hiện chữ cái đầu.
  final String? avatarUrl;

  /// Giới tính: 'male' (Nam) | 'female' (Nữ) | null (chưa khai, tài khoản cũ).
  final String? gender;

  const AuthSession({
    required this.token,
    required this.userId,
    required this.fullName,
    required this.email,
    required this.phone,
    this.avatarUrl,
    this.gender,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final user = (json['nguoiDung'] as Map).cast<String, dynamic>();
    return AuthSession(
      token: json['maTruyCap'] as String,
      userId: (user['maNguoiDung'] as num).toInt(),
      fullName: (user['hoTen'] as String?) ?? '',
      email: (user['email'] as String?) ?? '',
      phone: (user['soDienThoai'] as String?) ?? '',
      avatarUrl: user['anhDaiDien'] as String?,
      gender: user['gioiTinh'] as String?,
    );
  }
}
