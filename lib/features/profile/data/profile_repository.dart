import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/session/auth_session.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/features/profile/data/profile_api.dart';

/// Nguồn dữ liệu hồ sơ: gọi API rồi gộp kết quả vào phiên hiện tại (`CurrentSession`, đồng thời ghi
/// `SessionStorage` nên mở lại app / mất mạng vẫn xem được hồ sơ — G11.I7). Không giữ state hiển thị.
class ProfileRepository {
  const ProfileRepository();

  /// Còn token đăng nhập (đổi mật khẩu/ảnh cần đăng nhập).
  bool get isSignedIn => ApiClient.hasToken;

  /// Phiên đăng nhập hiện tại (null nếu chưa đăng nhập).
  AuthSession? get session => CurrentSession.current;

  /// Đổi đường dẫn tương đối của file tải lên thành URL đầy đủ để hiện ảnh.
  String resolveFileUrl(String pathOrUrl) => ApiClient.resolveFileUrl(pathOrUrl);

  /// Lấy hồ sơ mới nhất từ máy chủ và cập nhật phiên.
  Future<AuthSession?> fetchProfile() async {
    // Hồ sơ luôn có bản lưu (SessionStorage, ghi lại mỗi lần tải/sửa thành công): chờ ngắn (~8 giây)
    // rồi để màn Tài khoản dùng bản lưu khi mất mạng (G11.I7).
    final data = await ProfileApi.fetch(timeout: ApiClient.cachedRefreshTimeout);
    _mergeUser(data);
    return CurrentSession.current;
  }

  /// Cập nhật số điện thoại của tài khoản đang đăng nhập.
  Future<void> updatePhone(String phone) async {
    _mergeUser(await ProfileApi.updatePhone(phone));
  }

  /// Lưu hồ sơ lên máy chủ rồi cập nhật phiên.
  Future<AuthSession?> updateProfile({
    required String fullName,
    required String phone,
    required String email,
    String? gender,
  }) async {
    final data = await ProfileApi.update(fullName: fullName, phone: phone, email: email, gender: gender);
    _mergeUser(data);
    return CurrentSession.current;
  }

  /// Đổi mật khẩu (cần mật khẩu cũ).
  Future<void> changePassword({required String oldPassword, required String newPassword}) =>
      ProfileApi.changePassword(oldPassword: oldPassword, newPassword: newPassword);

  /// Đổi ảnh đại diện; thành công thì cập nhật phiên. Trả về đường dẫn ảnh mới.
  Future<String?> uploadAvatar(List<int> bytes, String filename) async {
    final url = await ProfileApi.uploadAvatar(bytes, filename);
    final session = CurrentSession.current;
    if (session != null && url != null) {
      CurrentSession.set(AuthSession(
        token: session.token,
        userId: session.userId,
        fullName: session.fullName,
        email: session.email,
        phone: session.phone,
        avatarUrl: url,
        gender: session.gender,
      ));
    }
    return url;
  }

  /// Gộp dữ liệu người dùng trả về từ API vào phiên hiện tại.
  void _mergeUser(dynamic data) {
    final session = CurrentSession.current;
    if (session == null || data is! Map) return;
    final map = data.cast<String, dynamic>();
    final user = map['nguoiDung'] is Map ? (map['nguoiDung'] as Map).cast<String, dynamic>() : map;
    CurrentSession.set(AuthSession(
      token: session.token,
      userId: session.userId,
      fullName: (user['hoTen'] as String?) ?? session.fullName,
      email: (user['email'] as String?) ?? session.email,
      phone: (user['soDienThoai'] as String?) ?? session.phone,
      avatarUrl: (user['anhDaiDien'] as String?) ?? session.avatarUrl,
      gender: user.containsKey('gioiTinh') ? user['gioiTinh'] as String? : session.gender,
    ));
  }
}
