
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:badminton_app/core/background/background_task_handler.dart';
import 'package:badminton_app/core/background/platform_check.dart';
import 'package:badminton_app/core/background/local_notifications.dart';
import 'package:badminton_app/core/network/api_client.dart';

/// Điều khiển service chạy ngầm (Android foreground service) để nhận thông báo khi app ở nền.
class BackgroundService {
  BackgroundService._();

  static const int _serviceId = 4101;
  static const String _askedBatteryKey = 'bg_asked_battery_opt';
  static bool _inited = false;

  /// Gọi 1 lần trong `main()` trước `runApp`.
  static void init() {
    if (!isAndroidApp || _inited) return;
    _inited = true;
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'dich_vu_nen',
        channelName: 'Nhận thông báo ở chế độ nền',
        channelDescription: 'Giữ kết nối để báo đơn đặt sân và tin nhắn mới',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(60000),
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  /// Xin các quyền cần thiết rồi bật service. Gọi sau khi đăng nhập / khôi phục phiên.
  static Future<void> start(BuildContext? context) async {
    if (!isAndroidApp) return;
    final token = ApiClient.token;
    if (token == null || token.isEmpty) return;
    try {
      // 1. Quyền hiện thông báo (Android 13+).
      await LocalNotifications.requestPermission();

      // 2. Lưu token cho isolate nền.
      await FlutterForegroundTask.saveData(key: kBgTokenKey, value: token);

      // 3. Bật / báo nối lại.
      if (await FlutterForegroundTask.isRunningService) {
        FlutterForegroundTask.sendDataToTask('reconnect');
      } else {
        await FlutterForegroundTask.startService(
          serviceId: _serviceId,
          notificationTitle: 'Đang nhận thông báo đặt sân',
          notificationText: 'Chạm để mở ứng dụng',
          notificationIcon: null,
          callback: backgroundStartCallback,
        );
      }

      // 4. Xin miễn tối ưu pin (một lần) để hệ thống không giết service.
      if (context != null && context.mounted) await _askBatteryOptimization(context);
    } catch (e) {
      debugPrint('[bg] không bật được service nền: $e');
    }
  }

  /// Tắt service (đăng xuất / hết phiên) và xóa token.
  static Future<void> stop() async {
    if (!isAndroidApp) return;
    try {
      await FlutterForegroundTask.removeData(key: kBgTokenKey);
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (e) {
      debugPrint('[bg] không tắt được service nền: $e');
    }
  }

  static Future<void> _askBatteryOptimization(BuildContext context) async {
    if (await FlutterForegroundTask.isIgnoringBatteryOptimizations) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_askedBatteryKey) ?? false) return;
    if (!context.mounted) return;
    await prefs.setBool(_askedBatteryKey, true);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nhận thông báo ổn định'),
        content: const Text(
          'Để không bỏ lỡ thông báo đơn đặt sân khi tắt màn hình hoặc thoát app, '
          'hãy cho phép ứng dụng chạy nền (không bị tối ưu pin).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cho phép')),
        ],
      ),
    );
    if (ok == true) await FlutterForegroundTask.requestIgnoreBatteryOptimization();
  }
}
