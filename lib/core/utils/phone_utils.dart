/// Chuẩn hoá và kiểm tra số điện thoại Việt Nam (khớp backend `MAU_KY_TU_SDT`).
/// Đặt ở `core/` để `Validators` và các feature dùng chung, không phụ thuộc `features/`.
class PhoneUtils {
  PhoneUtils._();

  /// Ký tự được phép gõ trong ô số điện thoại: chữ cái/ký hiệu lạ bị từ chối
  /// thay vì bị bỏ đi lặng lẽ khi chuẩn hoá.
  static final RegExp _phoneChars = RegExp(r'^\+?[\d\s.()\-]+$');

  /// Chuẩn hoá về dạng `0xxxxxxxxx` (bỏ ký tự lạ, đổi +84 thành 0).
  static String normalize(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('84') && digits.length >= 11) {
      digits = digits.substring(2);
    }
    if (digits.isNotEmpty && !digits.startsWith('0')) digits = '0$digits';
    return digits;
  }

  /// Số liên hệ hợp lệ theo backend: di động 10 số (03/05/07/08/09) hoặc số bàn 11 số (đầu 02).
  static bool isValidPhone(String raw) {
    final text = raw.trim();
    return _phoneChars.hasMatch(text) &&
        RegExp(r'^0([35789]\d{8}|2\d{9})$').hasMatch(normalize(text));
  }

  /// Số di động VN theo backend: 10 số, đầu số 03/05/07/08/09.
  static bool isValidMobile(String raw) {
    final text = raw.trim();
    return _phoneChars.hasMatch(text) &&
        RegExp(r'^0[35789]\d{8}$').hasMatch(normalize(text));
  }
}
