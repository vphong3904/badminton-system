import 'dart:async';
import 'package:badminton_app/core/network/api_client.dart';

/// Đồng hồ ước lượng theo thời gian MySQL; backend vẫn quyết định mọi hạn/trạng thái.
class ServerClock {
  ServerClock._();
  static int? _serverEpochMs;
  static Stopwatch? _elapsed;

  static DateTime now() {
    final epoch = _serverEpochMs;
    final elapsed = _elapsed;
    if (epoch == null || elapsed == null) return DateTime.now();
    return DateTime.fromMillisecondsSinceEpoch(epoch + elapsed.elapsedMilliseconds);
  }

  static bool get isSynced => _serverEpochMs != null;

  /// G11.J8.2: đặt lại mốc từ `gioMayChuEpochMs` mà API vừa trả (mới hơn lần `sync()` lúc mở app).
  /// Bỏ qua giá trị rỗng/không hợp lệ.
  static void syncFromServerEpoch(int? epochMs) {
    if (epochMs == null || epochMs <= 0) return;
    _serverEpochMs = epochMs;
    _elapsed = Stopwatch()..start();
  }

  /// G11.J8.2: số giây còn lại tới [deadlineEpochMs] (mili-giây epoch của máy chủ), theo giờ máy chủ ước lượng,
  /// không phụ thuộc đồng hồ điện thoại. Làm tròn lên, không bao giờ âm; `null` nếu chưa có hạn.
  static int? secondsUntil(int? deadlineEpochMs) {
    if (deadlineEpochMs == null) return null;
    final leftMs = deadlineEpochMs - now().millisecondsSinceEpoch;
    if (leftMs <= 0) return 0;
    return (leftMs + 999) ~/ 1000;
  }

  static Future<void> sync() async {
    try {
      final data = await ApiClient.get('/gio-may-chu', authenticated: false);
      if (data is Map) {
        final raw = data['epochMs'];
        final epoch = raw is num ? raw.toInt() : int.tryParse('$raw');
        if (epoch != null) {
          _serverEpochMs = epoch;
          _elapsed = Stopwatch()..start();
        }
      }
    } catch (_) {
      // Giữ mốc đồng bộ trước đó; nếu chưa có thì now() dùng giờ thiết bị tạm thời.
    }
  }
}
