import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/features/notifications/data/notifications_api.dart';
import 'package:badminton_app/features/notifications/model/notification_model.dart';

/// Nguồn dữ liệu thông báo: REST (`NotificationsApi`) + tín hiệu realtime Socket.IO `thong-bao:moi`.
/// Không giữ state hiển thị (việc của ViewModel).
class NotificationsRepository {
  const NotificationsRepository();

  /// Đã đăng nhập (có token).
  bool get isSignedIn => ApiClient.hasToken;

  /// Mỗi phần tử = một thông báo mới vừa được server INSERT cho người dùng.
  Stream<dynamic> get onNewNotification => SocketService.instance.on('thong-bao:moi');

  /// Đổi trạng thái kết nối realtime (để bật/tắt poll dự phòng).
  Listenable get realtimeStatus => SocketService.instance.status;

  bool get isRealtimeConnected => SocketService.instance.isConnected;

  Future<({List<AppNotification> items, int unread})> fetchPage({int page = 1}) =>
      NotificationsApi.fetch(page: page);

  Future<int> fetchUnreadCount() => NotificationsApi.fetchUnreadCount();

  Future<void> markRead(int id) => NotificationsApi.markRead(id);

  Future<void> markAllRead() => NotificationsApi.markAllRead();
}
