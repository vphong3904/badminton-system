import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/session/auth_session.dart';
import 'package:badminton_app/core/utils/phone_utils.dart';
import 'package:badminton_app/core/utils/text_utils.dart';

/// Gọi API đăng nhập/đăng ký: `/tai-khoan/dang-nhap`, `/tai-khoan/dang-ky` — chỉ gọi mạng và parse JSON.
/// Token, lưu phiên, sự kiện đăng nhập do `AuthRepository` lo. Hồ sơ/đổi mật khẩu nằm ở `features/profile`.
class AuthApi {
  AuthApi._();

  /// Đăng nhập bằng email.
  static Future<AuthSession> login(String email, String password) async {
    final data = await ApiClient.post(
      '/tai-khoan/dang-nhap',
      body: {'email': email.trim().toLowerCase(), 'matKhau': password},
    );
    return AuthSession.fromJson((data as Map).cast<String, dynamic>());
  }

  /// Đăng ký tài khoản khách hàng (đăng nhập bằng email).
  static Future<AuthSession> register({
    required String fullName,
    required String phone,
    required String email,
    required String password,
    required String gender, // 'male' | 'female'
  }) async {
    final data = await ApiClient.post(
      '/tai-khoan/dang-ky',
      body: {
        'matKhau': password,
        'hoTen': normalizeFullName(fullName),
        'soDienThoai': PhoneUtils.normalize(phone),
        'email': email.trim().toLowerCase(),
        'gioiTinh': gender,
      },
    );
    return AuthSession.fromJson((data as Map).cast<String, dynamic>());
  }
}
