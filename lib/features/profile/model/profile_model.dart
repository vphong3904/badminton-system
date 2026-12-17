/// Luật ảnh đại diện khi chọn từ thư viện (khớp backend `POST /tai-khoan/ca-nhan/anh`: JPG/PNG/WEBP ≤ 5MB).
class AvatarRules {
  AvatarRules._();

  static const int maxBytes = 5 * 1024 * 1024;

  static const String typeError = 'Chỉ nhận ảnh JPG, PNG, WEBP.';
  static const String sizeError = 'Ảnh tối đa 5MB.';
  static const String pickFailed =
      'Chưa chọn được ảnh. Bạn kiểm tra quyền truy cập ảnh rồi thử lại nhé.';

  static bool isAllowedName(String fileName) {
    final name = fileName.toLowerCase();
    return name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.png') || name.endsWith('.webp');
  }

  /// Thông báo lỗi nếu ảnh không hợp lệ (sai đuôi / quá lớn); null nếu dùng được.
  static String? check({required String fileName, required int length}) {
    if (!isAllowedName(fileName)) return typeError;
    if (length > maxBytes) return sizeError;
    return null;
  }
}
