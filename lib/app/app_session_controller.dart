import 'package:flutter/material.dart';

import 'package:badminton_app/core/background/background_service.dart';
import 'package:badminton_app/core/background/local_notifications.dart';
import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/session/auth_session.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/features/auth/data/auth_repository.dart';
import 'package:badminton_app/features/auth/model/auth_model.dart';
import 'package:badminton_app/features/auth/view/auth_flow.dart';
import 'package:badminton_app/features/booking_history/viewmodel/booking_history_viewmodel.dart';
import 'package:badminton_app/features/favorites/viewmodel/favorites_viewmodel.dart';
import 'package:badminton_app/features/notifications/viewmodel/notifications_viewmodel.dart';
import 'package:badminton_app/features/profile/data/profile_repository.dart';
import 'package:badminton_app/shared/app_snack.dart';

/// Vòng đời phiên đăng nhập của app: đăng nhập, khôi phục phiên, đăng xuất, phiên hết hạn (401),
/// socket bị từ chối token. Nằm ở `app/` (lớp lắp ghép) nên được phép biết nhiều feature.
class AppSessionController {
  AppSessionController({required this.contextOf, required this.history});

  /// Context của AppShell; null khi AppShell đã bị huỷ.
  final BuildContext? Function() contextOf;
  final BookingHistoryViewModel history;

  bool get isLoggedIn => CurrentSession.isLoggedIn;

  // ĐĂNG NHẬP

  Future<bool> authenticate(bool initialRegister) async {
    final context = contextOf();
    if (context == null) return false;
    final AuthResult? result = await showAuthPage(context: context, initialRegister: initialRegister);

    // Người dùng đóng trang đăng nhập hoặc đăng ký.
    final after = contextOf();
    if (after == null || result == null) return false;

    // Người dùng đang đăng nhập đã được cập nhật ở `CurrentSession`; `onSignedIn` khởi động phần còn lại.
    ScaffoldMessenger.of(after).showSingleSnackBar(
      SnackBar(
        duration: kBannerDuration,
        content: Text('Xin chào ${result.fullName}! Bạn đã đăng nhập thành công.'),
        backgroundColor: const Color(0xFF2FA672),
      ),
    );
    return true;
  }

  /// Đã đăng nhập thì true; chưa thì mở màn đăng nhập (đặt sân, cộng đồng...).
  Future<bool> ensureLoggedIn() async {
    if (isLoggedIn) return true;
    return authenticate(false);
  }

  /// Đăng nhập/đăng ký thành công (sự kiện `SessionEvents`).
  void onSignedIn(AuthSession session) {
    final context = contextOf();
    if (context != null) _startUserServices(context);
  }

  /// Tải lịch đặt và sân yêu thích của tài khoản, bật thông báo, nối socket, service chạy ngầm.
  void _startUserServices(BuildContext context) {
    history.loadMyBookings();
    FavoritesViewModel.instance.load();
    NotificationsViewModel.instance.start();
    SocketService.instance.connect();
    BackgroundService.start(context);
  }

  // KHÔI PHỤC PHIÊN

  /// Sau khi khôi phục phiên: làm mới hồ sơ (token hết hạn → 401 → tự đăng xuất) rồi khởi động như lúc vừa đăng nhập.
  /// [onLaunchedFromNotification]: app được mở bằng cách chạm thông báo lúc đã bị tắt hẳn.
  Future<void> afterRestoreSession({required VoidCallback onLaunchedFromNotification}) async {
    if (!isLoggedIn || !ApiClient.hasToken) return;
    await refreshProfile();
    var context = contextOf();
    if (context == null || !isLoggedIn) return;
    history.loadMyBookings();
    FavoritesViewModel.instance.load();
    NotificationsViewModel.instance.start();
    SocketService.instance.connect();
    context = contextOf();
    if (context == null) return;
    BackgroundService.start(context);
    if (await LocalNotifications.launchedFromNotification() && contextOf() != null) {
      onLaunchedFromNotification();
    }
  }

  /// Lấy hồ sơ mới nhất; `ProfileRepository` ghi vào `CurrentSession` nên màn tự cập nhật.
  Future<void> refreshProfile() async {
    if (!isLoggedIn || !ApiClient.hasToken) return;
    try {
      await const ProfileRepository().fetchProfile();
    } catch (_) {
      // Giữ thông tin hiện có nếu không tải được.
    }
  }

  DateTime? _lastSocketRecheck;

  /// Socket bị server từ chối vì token: hỏi REST xem phiên còn hợp lệ không.
  /// 401 → `ApiClient.onUnauthorized` tự đăng xuất; còn hợp lệ thì nối lại (tối đa 1 lần/30 giây
  /// để không lặp vô hạn nếu server vẫn từ chối).
  Future<void> recheckSocket() async {
    if (contextOf() == null || !isLoggedIn || !ApiClient.hasToken) return;
    final now = DateTime.now();
    final last = _lastSocketRecheck;
    if (last != null && now.difference(last) < const Duration(seconds: 30)) return;
    _lastSocketRecheck = now;
    try {
      await const ProfileRepository().fetchProfile();
      if (contextOf() != null && isLoggedIn && ApiClient.hasToken) SocketService.instance.connect();
    } catch (_) {
      // 401 đã được xử lý ở ApiClient; lỗi khác (mạng, tài khoản bị khóa) thì không nối lại.
    }
  }

  // ĐĂNG XUẤT

  void _signOutEverything() {
    // Ngắt socket và quên các phòng đang theo dõi trước khi xóa token.
    SocketService.instance.disconnect();
    BackgroundService.stop();
    // Xóa token đăng nhập để các API khách hàng không dùng lại phiên cũ.
    const AuthRepository().signOut();
    FavoritesViewModel.instance.clear();
    NotificationsViewModel.instance.clear();
    history.reset();
  }

  void logout() {
    _signOutEverything();
    final context = contextOf();
    if (context == null) return;
    ScaffoldMessenger.of(context).showSingleSnackBar(
      const SnackBar(duration: kBannerDuration, content: Text('Bạn đã đăng xuất tài khoản.')),
    );
  }

  bool _expiring = false;

  /// Phiên đăng nhập hết hạn (401): xoá trạng thái người dùng, báo và mở màn đăng nhập.
  void handleExpired() {
    if (_expiring || !isLoggedIn) return;
    _expiring = true;
    Future<void>.microtask(() async {
      final context = contextOf();
      if (context == null) {
        _expiring = false;
        return;
      }
      _signOutEverything();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSingleSnackBar(
          const SnackBar(
            duration: kBannerDuration,
            content: Text('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.'),
          ),
        );
      _expiring = false;
      await authenticate(false);
    });
  }
}
