/// Trang chủ/Tài khoản gọi hàm này để mở màn đăng nhập/đăng ký; trả true nếu đăng nhập thành công.
/// (Trước đây ở `features/auth/data/auth_callbacks.dart`; đưa xuống `core/` để feature khác không import `auth`.)
typedef AuthenticateCallback = Future<bool> Function(bool initialRegister);
