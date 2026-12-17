import 'package:flutter/widgets.dart';

import 'package:badminton_app/core/router/app_navigation.dart';

/// Thông tin tối thiểu của một thông báo để quyết định mở màn nào (không phụ thuộc model của feature `notifications`).
class NotificationRoute {
  /// `loai` của thông báo (vd `complaint_resolved`, `payment_auto_cancelled`, `team_accepted`).
  final String type;

  /// `loaiThamChieu`: `booking` | `payment` | `complaint` | `venue` | `team` | `player_post`...
  final String? refType;

  /// `maThamChieu`.
  final int? refId;

  const NotificationRoute({required this.type, this.refType, this.refId});
}

/// Xử lý một thông báo được chạm. Trả `true` nếu đã xử lý (dừng chuỗi), `false` nếu không phải việc của handler này.
/// [context] là context của màn Thông báo — handler tự `Navigator.pop`/`push` và phải kiểm `context.mounted` sau mỗi `await`.
typedef NotificationRouteHandler = Future<bool> Function(BuildContext context, NotificationRoute route);

/// Điều hướng khi chạm thông báo (R2.2): feature `notifications` chỉ gọi [open], còn việc mở đơn / khiếu nại /
/// cộng đồng / cơ sở do từng nơi sở hữu đăng ký handler ở `main.dart` (`setHandlers`).
/// Handler chạy theo thứ tự đăng ký, handler đầu tiên trả `true` thắng.
class NotificationRouter {
  NotificationRouter._();

  static List<NotificationRouteHandler> _handlers = const [];

  /// Thay toàn bộ danh sách handler (gọi lại an toàn khi khởi tạo lại).
  static void setHandlers(List<NotificationRouteHandler> handlers) => _handlers = List.unmodifiable(handlers);

  static void clear() => _handlers = const [];

  /// Mở đích của thông báo. Trả `false` nếu không handler nào nhận (thông báo chỉ để đọc).
  static Future<bool> open(BuildContext context, NotificationRoute route) async {
    for (final handler in _handlers) {
      if (await handler(context, route)) return true;
    }
    return false;
  }
}

/// Handler mặc định cho thông báo về đơn đặt sân (`booking` / `payment` / `complaint`): đóng màn Thông báo,
/// sang tab Lịch đặt và tải lại danh sách. Chỉ dùng [AppNavigation] nên nằm ở `core/`.
Future<bool> handleBookingNotification(BuildContext context, NotificationRoute route) async {
  final goesToBooking = route.refType == 'booking' || route.refType == 'payment' || route.refType == 'complaint';
  if (!goesToBooking) return false;
  // G11.J9: đơn tự hủy → sang Lịch đặt và mở đúng chi tiết đơn đó khi danh sách tải xong.
  // G11.J14: `refund_declined` (chủ sân từ chối hoàn tiền) cũng mở đúng đơn; thông báo gắn `refType='booking'`.
  if ((route.type == 'payment_auto_cancelled' || route.type == 'refund_declined') && route.refId != null) {
    AppNavigation.setPendingBookingId(route.refId!);
  }
  Navigator.pop(context);
  AppNavigation.requestOpenBookingHistory();
  return true;
}
