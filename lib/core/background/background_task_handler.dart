import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'package:badminton_app/core/background/local_notifications.dart';
import 'package:badminton_app/core/config/app_config.dart';

/// Khóa lưu token dùng chung giữa app và service nền.
const String kBgTokenKey = 'bg_token';

@pragma('vm:entry-point')
void backgroundStartCallback() {
  FlutterForegroundTask.setTaskHandler(NotificationTaskHandler());
}

/// Chạy trong isolate riêng của foreground service: giữ kết nối Socket.IO khi app bị thu nhỏ
/// hoặc vuốt tắt khỏi danh sách gần đây, và hiện thông báo hệ thống khi có `thong-bao:moi`.
class NotificationTaskHandler extends TaskHandler {
  io.Socket? _socket;
  String? _token;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await LocalNotifications.init();
    await _connect();
  }

  Future<void> _connect() async {
    final token = await FlutterForegroundTask.getData<String>(key: kBgTokenKey);
    if (token == null || token.isEmpty) return;
    if (_socket != null && _token == token) {
      if (_socket!.disconnected) _socket!.connect();
      return;
    }
    _teardown();
    _token = token;

    final socket = io.io(
      AppConfig.socketUrl,
      io.OptionBuilder()
          .setTransports(<String>['websocket', 'polling'])
          .setAuth(<String, dynamic>{'token': token})
          .enableReconnection()
          .setReconnectionDelay(2000)
          .setReconnectionDelayMax(30000)
          .disableAutoConnect()
          .build(),
    );
    _socket = socket;
    socket.on('thong-bao:moi', (data) => _onNotification(data));
    // G18.F3: tin chat mới ở phòng mà app không mở → thông báo hệ thống khi app ở nền.
    socket.on('chat:co-tin-moi', (data) => _onChatMessage(data));
    socket.connect();
  }

  Future<void> _onNotification(dynamic data) async {
    // App đang mở: màn hình chính đã tự hiện banner, không báo trùng.
    if (await FlutterForegroundTask.isAppOnForeground) return;
    final map = data is Map ? data : const <dynamic, dynamic>{};
    final title = '${map['tieuDe'] ?? 'Thông báo mới'}';
    final body = '${map['noiDung'] ?? ''}';
    final rawId = map['maThongBao'];
    final id = rawId is num ? rawId.toInt() : DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await LocalNotifications.show(id: id % 2147483647, title: title, body: body);
  }

  /// G18.F3: `chat:co-tin-moi` (server không gửi cho người gửi). App đang mở thì AppShell đã tự hiện banner.
  /// Mỗi phòng dùng một mã thông báo cố định → tin mới thay cho tin cũ của phòng đó, không chất đống.
  /// Giới hạn: app bị tắt hẳn (service dừng) thì chưa nhận được vì chưa có FCM.
  Future<void> _onChatMessage(dynamic data) async {
    if (await FlutterForegroundTask.isAppOnForeground) return;
    final map = data is Map ? data : const <dynamic, dynamic>{};
    final room = '${map['tieuDe'] ?? ''}'.trim();
    final sender = '${map['tenNguoiGui'] ?? ''}'.trim();
    final content = '${map['noiDung'] ?? ''}'.trim();
    final rawRoom = map['maPhong'];
    final roomId = rawRoom is num ? rawRoom.toInt() : int.tryParse('$rawRoom') ?? 0;
    await LocalNotifications.show(
      id: (1000000000 + roomId) % 2147483647,
      title: room.isEmpty ? 'Tin nhắn mới' : room,
      body: sender.isEmpty ? content : '$sender: $content',
    );
  }

  void _teardown() {
    final socket = _socket;
    _socket = null;
    if (socket == null) return;
    try {
      socket.clearListeners();
      socket.dispose();
    } catch (_) {}
  }

  /// Chạy định kỳ (60 giây): nối lại nếu socket rớt mà thư viện chưa tự nối được.
  @override
  void onRepeatEvent(DateTime timestamp) {
    final socket = _socket;
    if (socket != null && socket.disconnected) socket.connect();
  }

  /// App gửi token mới (đăng nhập lại) hoặc yêu cầu nối lại.
  @override
  void onReceiveData(Object data) {
    if (data == 'reconnect') unawaited(_connect());
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _teardown();
  }

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.launchApp();
  }
}
