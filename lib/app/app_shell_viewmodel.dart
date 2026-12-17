import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';

/// State của khung ứng dụng (R12.1): chỉ giữ **tab đang xem** và **số đơn chờ thanh toán** (badge tab Tài khoản).
/// Dữ liệu cơ sở / lịch đặt / hồ sơ do ViewModel của từng feature và `CurrentSession` giữ.
class AppShellViewModel extends SafeChangeNotifier {
  /// [pendingPaymentCount] đọc từ nơi giữ danh sách lịch đặt; [source] là nơi báo khi số đó có thể đã đổi.
  AppShellViewModel({required int Function() pendingPaymentCount, required Listenable source})
      : _pendingPaymentCount = pendingPaymentCount,
        _source = source {
    _source.addListener(safeNotify);
  }

  final int Function() _pendingPaymentCount;
  final Listenable _source;

  // Các tab khách hàng (G8.7: Cộng đồng ở giữa).
  static const int tabHome = 0;
  static const int tabSearch = 1;
  static const int tabCommunity = 2;
  static const int tabBookings = 3;
  static const int tabProfile = 4;
  static const int tabCount = 5;

  int _tab = tabHome;

  /// Tab hiện tại (luôn trong 0..[tabCount]-1).
  int get tab => _tab;

  void setTab(int value) {
    final next = value.clamp(0, tabCount - 1).toInt();
    if (next == _tab) return;
    _tab = next;
    safeNotify();
  }

  /// Trang chủ và Cộng đồng có header màu → icon thanh trạng thái màu sáng.
  bool get hasColoredHeader => _tab == tabHome || _tab == tabCommunity;

  /// Số đơn chưa hủy đang chờ thanh toán (0 khi tải Lịch đặt lỗi kết nối, G11.I10).
  int get pendingPaymentCount => _pendingPaymentCount();

  @override
  void dispose() {
    _source.removeListener(safeNotify);
    super.dispose();
  }
}
