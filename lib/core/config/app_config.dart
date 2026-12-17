/// Cấu hình dùng chung của ứng dụng.
class AppConfig {
  AppConfig._();

  static const String appName = 'Badminton Booking';

  /// Địa chỉ API backend (đã gồm tiền tố `/api`).
  ///
  /// Mặc định `10.0.2.2` là máy host khi chạy trên Android Emulator.
  /// Chạy trên điện thoại thật hoặc khi đã triển khai server, truyền địa chỉ
  /// khi build, ví dụ:
  ///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000/api
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    //defaultValue: 'https://badminton-system-c2fac.containers.snapdeploy.app/api',
    //defaultValue: 'http://localhost:3000/api',
    defaultValue: 'http://180.93.99.141:3000/api',
  );

  /// Địa chỉ máy chủ Socket.IO (G8.7). Cùng máy chủ với API nên mặc định lấy
  /// từ [apiBaseUrl] bỏ phần `/api`. Cần đổi riêng thì truyền khi build:
  ///   flutter run --dart-define=SOCKET_URL=http://192.168.1.10:3000
  static String get socketUrl {
    const override = String.fromEnvironment('SOCKET_URL');
    if (override.isNotEmpty) return override;
    final uri = Uri.parse(apiBaseUrl);
    return '${uri.scheme}://${uri.authority}';
  }
}
