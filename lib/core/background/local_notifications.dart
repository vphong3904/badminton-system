
import 'package:badminton_app/core/background/platform_check.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:badminton_app/core/router/app_navigation.dart';

/// Thông báo hệ thống (hiện trên thanh trạng thái / màn hình khóa) cho thông báo mới từ server.
///
/// Dùng được ở cả isolate chính lẫn isolate của service chạy ngầm (mỗi isolate gọi [init] riêng).
class LocalNotifications {
  LocalNotifications._();

  static const String channelId = 'thong_bao_moi';
  static const String channelName = 'Thông báo đặt sân';
  static const String channelDesc = 'Đơn đặt sân, thanh toán, hoàn tiền, tin nhắn cộng đồng';

  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready || !isAndroidApp) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(
      settings,
      // Chạm vào thông báo khi app đang chạy → mở màn Thông báo.
      onDidReceiveNotificationResponse: (_) => AppNavigation.requestOpenNotifications(),
    );
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            channelId,
            channelName,
            description: channelDesc,
            importance: Importance.high,
          ),
        );
    _ready = true;
  }

  /// Xin quyền hiện thông báo (Android 13+). Trả về true nếu được phép.
  static Future<bool> requestPermission() async {
    if (!isAndroidApp) return true;
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final granted = await android?.requestNotificationsPermission();
    return granted ?? true;
  }

  /// True nếu app được phép hiện thông báo.
  static Future<bool> isPermitted() async {
    if (!isAndroidApp) return true;
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? true;
  }

  /// App được mở bằng cách chạm vào thông báo (lúc app đã bị tắt hẳn)?
  static Future<bool> launchedFromNotification() async {
    if (!isAndroidApp) return false;
    await init();
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp ?? false;
  }

  static Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!isAndroidApp) return;
    await init();
    await _plugin.show(
      id,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDesc,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.message,
          styleInformation: BigTextStyleInformation(''),
        ),
      ),
    );
  }
}
