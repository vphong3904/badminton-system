import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Một bản lưu đọc được từ máy
class CacheEntry {
  /// Dữ liệu JSON đã lưu (Map/List/...).
  final dynamic data;

  /// Thời điểm ghi bản lưu (giờ máy) — hiển thị "Dữ liệu lưu lúc HH:mm dd/MM".
  final DateTime savedAt;

  const CacheEntry({required this.data, required this.savedAt});

  /// `Dữ liệu lưu lúc 14:05 28/11`.
  String get savedAtLabel => 'Dữ liệu lưu lúc ${LocalCache.formatSavedAt(savedAt)}';
}

/// Bản lưu offline trên máy bằng `shared_preferences`
///
/// - Khóa có tiền tố + phiên bản (`cache_v1_...`); đổi [version] thì bản lưu cũ tự bị bỏ qua.
/// - Dữ liệu riêng của tài khoản (hồ sơ, yêu thích) gắn `userId`: đọc bằng tài khoản khác → coi như không có.
/// - **Không dùng cho đơn đặt sân / thanh toán / Cộng đồng / chat / thông báo** (bắt buộc online).
/// - Mọi hàm đều nuốt lỗi: không ghi/đọc được bản lưu thì chỉ mất tính năng offline, không làm hỏng app.
class LocalCache {
  LocalCache._();

  /// Tăng khi đổi cấu trúc dữ liệu lưu.
  static const int version = 1;

  static const String _prefix = 'cache_v$version';

  /// Tiền tố riêng cho dữ liệu của một tài khoản (dùng khi cần xóa theo nhóm).
  static const String _userPart = 'u_';
  static const String _publicPart = 'p_';

  static String _fullKey(String key, {required bool perUser}) =>
      '${_prefix}_${perUser ? _userPart : _publicPart}$key';

  /// Ghi [data] (đã là JSON thuần: Map/List/String/num/bool/null) vào khóa [key].
  /// [userId] khác null → bản lưu của tài khoản đó.
  static Future<void> write(String key, Object? data, {int? userId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _fullKey(key, perUser: userId != null),
        jsonEncode(<String, dynamic>{
          'v': version,
          'userId': userId,
          'savedAt': DateTime.now().millisecondsSinceEpoch,
          'data': data,
        }),
      );
    } catch (_) {
      // Hết chỗ/không ghi được: bỏ qua.
    }
  }

  /// Đọc khóa [key]. [userId] phải khớp với lúc ghi, không khớp hoặc hỏng → null.
  static Future<CacheEntry?> read(String key, {int? userId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_fullKey(key, perUser: userId != null));
      if (raw == null || raw.isEmpty) return null;
      final map = (jsonDecode(raw) as Map).cast<String, dynamic>();
      if (map['v'] != version) return null;
      if ((map['userId'] as num?)?.toInt() != userId) return null;
      final at = (map['savedAt'] as num?)?.toInt();
      return CacheEntry(
        data: map['data'],
        savedAt: at == null
            ? DateTime.now()
            : DateTime.fromMillisecondsSinceEpoch(at),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> remove(String key, {bool perUser = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_fullKey(key, perUser: perUser));
    } catch (_) {}
  }

  /// Xóa **dữ liệu riêng của tài khoản** (hồ sơ, yêu thích + chi tiết sân yêu thích).
  /// Gọi khi đăng xuất và khi bị 401 (`AuthRepository.signOut`).
  static Future<void> clearUserData() => _clearWhere(
        (k) => k.startsWith('${_prefix}_$_userPart'),
      );

  /// Xóa toàn bộ bản lưu của app (cả danh sách cơ sở công khai).
  static Future<void> clearAll() => _clearWhere((k) => k.startsWith('cache_v'));

  static Future<void> _clearWhere(bool Function(String key) test) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys().where(test).toList()) {
        await prefs.remove(key);
      }
    } catch (_) {}
  }

  /// `HH:mm dd/MM`.
  static String formatSavedAt(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)} ${two(at.day)}/${two(at.month)}';
  }
}
