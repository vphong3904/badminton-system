import 'package:flutter/foundation.dart';

/// Yêu cầu điều hướng toàn ứng dụng (thay `AppNavigation`): màn bất kỳ phát yêu cầu, `AppShell` lắng nghe và thực hiện.
/// Không giữ `BuildContext`, không phụ thuộc feature nào nên nằm ở `core/`.
class AppNavigation {
  AppNavigation._();

  /// Thời gian giữ đơn chờ mở; quá hạn thì bỏ (giữ nguyên hành vi cũ: 30 giây).
  static const Duration pendingBookingTtl = Duration(seconds: 30);

  // LỊCH ĐẶT

  /// Tăng giá trị để `AppShell` chuyển sang tab "Lịch đặt" và tải lại danh sách đơn.
  /// Dùng sau khi khách gửi ảnh chuyển khoản xong (đặt lịch thành công, chờ chủ sân duyệt).
  static final ValueNotifier<int> openBookingHistory = ValueNotifier<int>(0);

  static void requestOpenBookingHistory() => openBookingHistory.value++;

  /// G11.J9: đơn cần mở chi tiết sau khi sang tab Lịch đặt (thông báo `payment_auto_cancelled`...).
  /// Màn Lịch đặt lấy đơn này ngay khi danh sách tải xong; quá [pendingBookingTtl] không ai lấy thì bỏ.
  static int? _pendingBookingId;
  static DateTime? _pendingBookingAt;

  static void setPendingBookingId(int id) {
    _pendingBookingId = id;
    _pendingBookingAt = DateTime.now();
  }

  /// Xem đơn đang chờ mở (null nếu không có hoặc đã quá hạn); không xóa.
  static int? peekPendingBookingId() {
    final at = _pendingBookingAt;
    if (_pendingBookingId == null || at == null) return null;
    if (DateTime.now().difference(at) > pendingBookingTtl) {
      clearPendingBookingId();
      return null;
    }
    return _pendingBookingId;
  }

  static void clearPendingBookingId() {
    _pendingBookingId = null;
    _pendingBookingAt = null;
  }

  // THÔNG BÁO

  /// Tăng giá trị để `AppShell` mở màn Thông báo (khi người dùng chạm vào thông báo hệ thống).
  static final ValueNotifier<int> openNotifications = ValueNotifier<int>(0);

  static void requestOpenNotifications() => openNotifications.value++;

  // CHAT

  /// G18.F1: phòng chat đang mở trên màn hình (null nếu không mở phòng nào) — để không hiện banner tin mới trùng.
  static int? openChatRoomId;
}
