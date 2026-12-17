import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/session/auth_session.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/session/session_events.dart';
import 'package:badminton_app/core/storage/local_cache.dart';
import 'package:badminton_app/core/storage/session_storage.dart';
import 'package:badminton_app/features/auth/data/auth_api.dart';

/// Nguồn dữ liệu đăng nhập: gọi API, giữ token ở `ApiClient`, lưu/khôi phục phiên trên máy
/// (`SessionStorage`), cập nhật `CurrentSession` và phát sự kiện đăng nhập. Không giữ state hiển thị.
class AuthRepository {
  const AuthRepository();

  /// Đăng nhập bằng email + mật khẩu; thành công thì bắt đầu phiên mới.
  Future<AuthSession> login(String email, String password) async =>
      _startSession(await AuthApi.login(email, password));

  /// Đăng ký tài khoản khách hàng; thành công thì đăng nhập luôn.
  Future<AuthSession> register({
    required String fullName,
    required String phone,
    required String email,
    required String password,
    required String gender,
  }) async =>
      _startSession(
        await AuthApi.register(
          fullName: fullName,
          phone: phone,
          email: email,
          password: password,
          gender: gender,
        ),
      );

  /// Khôi phục phiên đã lưu khi mở app (gọi 1 lần trước `runApp`).
  /// Trả về null nếu chưa từng đăng nhập hoặc đã đăng xuất.
  Future<AuthSession?> restoreSession() async {
    final saved = await SessionStorage.load();
    if (saved == null) return null;
    CurrentSession.set(saved, persist: false);
    ApiClient.setToken(saved.token);
    return saved;
  }

  /// Đăng xuất (và dùng khi 401): xóa phiên, token, bản lưu phiên.
  void signOut() {
    CurrentSession.set(null);
    ApiClient.clearToken();
    SessionStorage.clear();
    // Đăng xuất và 401 (đều đi qua đây): xóa bản lưu riêng của tài khoản — yêu thích + chi tiết (G11.I2).
    LocalCache.clearUserData();
  }

  AuthSession _startSession(AuthSession session) {
    ApiClient.setToken(session.token);
    CurrentSession.set(session); // đồng thời ghi SessionStorage
    SessionEvents.notifySignedIn(session);
    return session;
  }
}
