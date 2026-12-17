import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/api_routes.dart';
import 'package:badminton_app/core/utils/phone_utils.dart';
import 'package:badminton_app/core/utils/text_utils.dart';

/// Gọi API hồ sơ tài khoản: `/tai-khoan/ca-nhan`, `/tai-khoan/doi-mat-khau`, `/tai-khoan/ca-nhan/anh`
/// — chỉ gọi mạng, trả JSON thô. Gộp vào phiên hiện tại do `ProfileRepository` làm.
class ProfileApi {
  ProfileApi._();

  /// Lấy hồ sơ mới nhất từ máy chủ.
  static Future<dynamic> fetch({Duration? timeout}) => ApiClient.get(ApiRoutes.profile, timeout: timeout);

  /// Cập nhật số điện thoại.
  static Future<dynamic> updatePhone(String phone) =>
      ApiClient.patch(ApiRoutes.profile, body: {'soDienThoai': PhoneUtils.normalize(phone)});

  /// Lưu hồ sơ (họ tên, số điện thoại, email, giới tính nếu có).
  static Future<dynamic> update({
    required String fullName,
    required String phone,
    required String email,
    String? gender, // 'male' | 'female'; null = không đổi
  }) =>
      ApiClient.patch(
        ApiRoutes.profile,
        body: {
          'hoTen': normalizeFullName(fullName),
          'soDienThoai': PhoneUtils.normalize(phone),
          'email': email.trim().toLowerCase(),
          if (gender != null) 'gioiTinh': gender,
        },
      );

  /// Đổi mật khẩu (cần mật khẩu cũ).
  static Future<void> changePassword({required String oldPassword, required String newPassword}) async {
    await ApiClient.post(
      ApiRoutes.changePassword,
      body: {'matKhauCu': oldPassword, 'matKhauMoi': newPassword},
    );
  }

  /// Đổi ảnh đại diện (`POST /tai-khoan/ca-nhan/anh`). Trả về đường dẫn ảnh mới (null nếu máy chủ không trả).
  static Future<String?> uploadAvatar(List<int> bytes, String filename) async {
    final data = await ApiClient.postFileBytes(
      '/tai-khoan/ca-nhan/anh',
      field: 'tepAnh',
      bytes: bytes,
      filename: filename,
    );
    return data is Map ? data['anhDaiDien'] as String? : null;
  }
}
