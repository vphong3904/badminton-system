import 'package:flutter/material.dart';

import 'package:badminton_app/core/router/app_navigation.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/shared/app_snack.dart';

/// Banner (SnackBar) khi đang mở app: có thông báo mới, có tin chat mới.
class InAppBanners {
  InAppBanners({
    required this.contextOf,
    required this.reloadBookings,
    required this.openNotifications,
    required this.openChatRoom,
  });

  final BuildContext? Function() contextOf;

  /// Thông báo mới thường kèm đổi đơn → tải lại lịch đặt ngầm.
  final VoidCallback reloadBookings;
  final VoidCallback openNotifications;
  final void Function(int roomId) openChatRoom;

  void onNewNotification(int count) {
    final context = contextOf();
    if (context == null) return;
    reloadBookings();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(
        SnackBar(
          duration: kBannerDuration,
          content: Text('Bạn có $count thông báo mới.'),
          action: SnackBarAction(label: 'Xem', onPressed: openNotifications),
        ),
      );
  }

  /// G18.F1: có tin chat mới (server chỉ gửi cho thành viên khác người gửi).
  /// Đang mở đúng phòng đó thì không báo (tin đã hiện ngay trong phòng).
  void onNewChatMessage(dynamic raw) {
    final context = contextOf();
    if (context == null || !CurrentSession.isLoggedIn || raw is! Map) return;
    final roomIdRaw = raw['maPhong'];
    final roomId = roomIdRaw is num ? roomIdRaw.toInt() : int.tryParse('$roomIdRaw');
    if (roomId == null || roomId == AppNavigation.openChatRoomId) return;
    final sender = '${raw['tenNguoiGui'] ?? ''}'.trim();
    final content = '${raw['noiDung'] ?? ''}'.trim();
    final text = sender.isEmpty ? content : '$sender: $content';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(
        SnackBar(
          duration: kBannerDuration,
          content: Text(text.isEmpty ? 'Bạn có tin nhắn mới.' : text, maxLines: 2, overflow: TextOverflow.ellipsis),
          action: SnackBarAction(label: 'Xem', onPressed: () => openChatRoom(roomId)),
        ),
      );
  }
}
