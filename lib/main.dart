import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:badminton_app/app/app_session_controller.dart';
import 'package:badminton_app/app/app_shell_viewmodel.dart';
import 'package:badminton_app/app/booking_launcher.dart';
import 'package:badminton_app/app/chat_navigator.dart';
import 'package:badminton_app/app/in_app_banners.dart';
import 'package:badminton_app/core/background/background_service.dart';
import 'package:badminton_app/core/background/local_notifications.dart';
import 'package:badminton_app/core/config/app_config.dart';
import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/router/app_navigation.dart';
import 'package:badminton_app/core/router/notification_router.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/session/session_events.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/time/server_clock.dart';
import 'package:badminton_app/features/auth/data/auth_repository.dart';
import 'package:badminton_app/features/booking_history/data/booking_court_move_actions.dart';
import 'package:badminton_app/features/booking_history/data/booking_history_repository.dart';
import 'package:badminton_app/features/booking_history/view/screens/booking_history_screen.dart';
import 'package:badminton_app/features/booking_history/view/widgets/refund_account_sheet.dart';
import 'package:badminton_app/features/booking_history/viewmodel/booking_history_viewmodel.dart';
import 'package:badminton_app/features/community/view/community_notification_handler.dart';
import 'package:badminton_app/features/community/view/screens/community_screen.dart';
import 'package:badminton_app/features/complaint/view/complaint_notification_handler.dart';
import 'package:badminton_app/features/favorites/data/favorites_repository.dart';
import 'package:badminton_app/features/favorites/view/screens/favorites_screen.dart';
import 'package:badminton_app/features/favorites/viewmodel/favorites_viewmodel.dart';
import 'package:badminton_app/features/notifications/data/notifications_repository.dart';
import 'package:badminton_app/features/notifications/view/screens/notifications_screen.dart';
import 'package:badminton_app/features/notifications/viewmodel/notifications_viewmodel.dart';
import 'package:badminton_app/features/profile/view/screens/profile_screen.dart';
import 'package:badminton_app/features/venue/data/venue_repository.dart';
import 'package:badminton_app/features/venue/view/screens/home_screen.dart';
import 'package:badminton_app/features/venue/view/screens/search_screen.dart';
import 'package:badminton_app/features/venue/view/screens/venue_detail_screen.dart';
import 'package:badminton_app/features/venue/viewmodel/home_viewmodel.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/app_bottom_bar.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/shared/court_move_actions.dart';
import 'package:badminton_app/shared/login_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Giao diện mobile: dọc, thanh trạng thái/điều hướng trong suốt (nội dung vẽ tràn viền).
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));

  // Service chạy ngầm + thông báo hệ thống (Android).
  BackgroundService.init();
  await LocalNotifications.init();

  // Khôi phục token đã lưu: thoát app mở lại vẫn còn đăng nhập.
  await const AuthRepository().restoreSession();
  // Chưa đăng nhập: nạp sân yêu thích đã lưu trên máy (đăng nhập xong sẽ tự gộp vào tài khoản).
  // Lắp phụ thuộc chéo feature ở đây (favorites không import auth/venue_detail).
  FavoritesViewModel.setup(
    FavoritesRepository(
      currentUserId: () => CurrentSession.userId,
      prefetchVenueDetail: VenueRepository.instance.prefetchFavorite,
    ),
  );
  await FavoritesViewModel.instance.init();
  // Lịch đặt: xóa đánh giá đi qua feature venue (booking_history không import venue).
  BookingHistoryRepository.setup(
    BookingHistoryRepository(deleteReview: VenueRepository.instance.deleteReview),
  );
  // Thông báo: số chưa đọc dùng chung + thao tác chuyển sân (notifications không import booking/booking_history).
  NotificationsViewModel.setup(const NotificationsRepository());
  CourtMoveActions.register(
    BookingCourtMoveActions(
      openRefundAccountForm: (context, {required bookingId, required refundAmount}) =>
          showRefundAccountSheet(context, bookingId: bookingId, refundAmount: refundAmount),
    ),
  );
  await ServerClock.sync();

  runApp(const BadmintonApp());
}

// BADMINTON APP

class BadmintonApp extends StatelessWidget {
  const BadmintonApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // Giữ cỡ chữ hệ thống nhưng chặn mức quá lớn làm vỡ bố cục; chạm ngoài ô nhập thì ẩn bàn phím.
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.15,
            ),
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      // G11.F8: route gốc đặt tên 'shell' để các màn đặt sân/thanh toán `popUntil` về đúng AppShell (không dựng lại, giữ cuộn).
      initialRoute: 'shell',
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'shell'),
        builder: (_) => const AppShell(),
      ),
    );
  }
}

// APP SHELL
// Khung ứng dụng mỏng: lắp ViewModel + các bộ điều phối ở `app/`, dựng 5 tab.
// Dữ liệu: tab + số đơn chờ → AppShellViewModel; cơ sở → HomeViewModel; lịch đặt → BookingHistoryViewModel;
// hồ sơ → CurrentSession. Phiên/đặt sân/chat/banner → `app/`.

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late final HomeViewModel _home = HomeViewModel();
  late final BookingHistoryViewModel _history = BookingHistoryViewModel(courts: () => _home.allCourts);
  late final AppShellViewModel _shell = AppShellViewModel(
    pendingPaymentCount: () => _history.pendingPaymentCount,
    source: _history,
  );

  late final AppSessionController _session = AppSessionController(contextOf: _contextOrNull, history: _history);
  late final ChatNavigator _chat = ChatNavigator(contextOf: _contextOrNull, ensureLoggedIn: _session.ensureLoggedIn);
  late final BookingLauncher _booking = BookingLauncher(contextOf: _contextOrNull, session: _session, history: _history);
  late final InAppBanners _banners = InAppBanners(
    contextOf: _contextOrNull,
    reloadBookings: () => _history.loadMyBookings(background: true),
    openNotifications: openNotifications,
    openChatRoom: _chat.openRoom,
  );

  StreamSubscription<dynamic>? _chatNewSub;
  void Function()? _removeSignedInListener;

  BuildContext? _contextOrNull() => mounted ? context : null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ServerClock.sync();

    LoginGate.openLogin = () => _session.authenticate(false); // cổng "cần đăng nhập" dùng chung
    ApiClient.onUnauthorized = _session.handleExpired; // 401 ở bất kỳ API nào: đăng xuất + mời đăng nhập lại
    _removeSignedInListener = SessionEvents.addSignedInListener(_session.onSignedIn);
    SocketService.instance.onAuthLost = _session.recheckSocket;

    AppNavigation.openBookingHistory.addListener(_onOpenBookingHistory);
    AppNavigation.openNotifications.addListener(_onOpenNotificationsEvent);

    NotificationsViewModel.instance.onNewArrived = _banners.onNewNotification;
    // Chạm thông báo → mở đúng đích; thứ tự = độ ưu tiên (khiếu nại → cộng đồng → đơn đặt → cơ sở).
    NotificationRouter.setHandlers([
      handleComplaintNotification,
      handleCommunityNotification,
      handleBookingNotification,
      _openVenueFromNotification,
    ]);
    _chatNewSub = SocketService.instance.on('chat:co-tin-moi').listen(_banners.onNewChatMessage);

    // Realtime: mỗi ViewModel tự nghe phần của mình.
    _history.onNotice = _showNotice;
    _history.startRealtime();
    _home.startRealtime();
    FavoritesViewModel.instance.startRealtime();

    _home.loadCourts(); // API công khai: khách chưa đăng nhập vẫn xem được

    // Khôi phục phiên độc lập với việc tải sân: sân lỗi/chậm cũng không làm mất hồ sơ, thông báo, socket.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _session.afterRestoreSession(onLaunchedFromNotification: openNotifications);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ServerClock.sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _chatNewSub?.cancel();
    FavoritesViewModel.instance.stopRealtime();
    _home.dispose();
    _history.dispose();
    _shell.dispose();
    AppNavigation.openBookingHistory.removeListener(_onOpenBookingHistory);
    AppNavigation.openNotifications.removeListener(_onOpenNotificationsEvent);
    _removeSignedInListener?.call();
    if (ApiClient.onUnauthorized == _session.handleExpired) ApiClient.onUnauthorized = null;
    LoginGate.openLogin = null;
    NotificationsViewModel.instance.onNewArrived = null;
    NotificationsViewModel.instance.stop();
    NotificationRouter.clear();
    SocketService.instance.onAuthLost = null;
    SocketService.instance.disconnect();
    super.dispose();
  }

  // ĐIỀU HƯỚNG

  void _onOpenNotificationsEvent() {
    if (mounted) openNotifications();
  }

  void _onOpenBookingHistory() {
    if (!mounted || !_session.isLoggedIn) return;
    _shell.setTab(AppShellViewModel.tabBookings);
    _history.loadMyBookings();
  }

  void _showNotice(String message) {
    final context = _contextOrNull();
    if (context == null) return;
    ScaffoldMessenger.of(context).showSingleSnackBar(SnackBar(duration: kBannerDuration, content: Text(message)));
  }

  /// Thông báo đánh giá (venue): mở chi tiết cơ sở, không có trong danh sách thì về trang chủ.
  Future<bool> _openVenueFromNotification(BuildContext context, NotificationRoute route) async {
    final maCoSo = route.refId;
    if (route.refType != 'venue' || maCoSo == null) return false;
    Navigator.pop(context);
    final courts = _home.allCourts;
    final index = courts.indexWhere((item) => item.apiId == maCoSo);
    if (index >= 0) {
      openCourt(courts[index]);
    } else {
      _shell.setTab(AppShellViewModel.tabHome);
    }
    return true;
  }

  /// Mở màn Thông báo (yêu cầu đăng nhập).
  Future<void> openNotifications() async {
    if (!await _session.ensureLoggedIn() || !mounted) return;
    await Navigator.push<void>(context, MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
    NotificationsViewModel.instance.refresh();
  }

  void openFavorites() {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => FavoritesScreen(courts: _home.allCourts, onBook: openCourt)),
    );
  }

  void openCourt(Court court) {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => VenueDetailScreen(court: court, onBook: () => _booking.tryBooking(court)),
      ),
    );
  }

  void _logout() {
    _session.logout();
    _shell.setTab(AppShellViewModel.tabHome);
  }

  // 5 TAB KHÁCH HÀNG: Trang chủ, Tìm kiếm, Cộng đồng, Lịch đặt, Tài khoản

  List<Widget> _buildCustomerPages() {
    final session = CurrentSession.current; // hồ sơ đọc từ CurrentSession
    return [
      HomeScreen(
        viewModel: _home,
        loggedInEmail: session?.email,
        loggedInName: session?.fullName,
        loggedInPhone: session?.phone,
        onAuthenticate: _session.authenticate,
        onLogout: _logout,
        onOpenNotifications: openNotifications,
        onOpenChats: _chat.openList,
        onOpenSearch: () => _shell.setTab(AppShellViewModel.tabSearch),
        onBook: openCourt,
      ),
      SafeArea(child: SearchScreen(courts: _home.allCourts, onBook: openCourt)),
      // Không bọc SafeArea: màn tự vẽ header xanh phủ cả thanh trạng thái.
      CommunityScreen(
        requireLogin: _session.ensureLoggedIn,
        active: _shell.tab == AppShellViewModel.tabCommunity,
        isLoggedIn: _session.isLoggedIn,
      ),
      SafeArea(child: BookingHistoryScreen(viewModel: _history, links: _booking.historyLinks)),
      SafeArea(
        child: ProfileScreen(
          onOpenFavorites: openFavorites,
          onOpenHistory: () {
            _shell.setTab(AppShellViewModel.tabBookings);
            _history.loadMyBookings();
          },
          onOpenNotifications: openNotifications,
          onOpenChats: _chat.openList,
          pendingPaymentCount: _shell.pendingPaymentCount, // G11.I10: lỗi tải thì không hiện số cũ
          isLoggedIn: _session.isLoggedIn,
          displayName: session?.fullName,
          email: session?.email,
          phone: session?.phone,
          onAuthenticate: _session.authenticate,
          onLogout: _logout,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[_shell, _home, _history, CurrentSession.notifier]),
      builder: (context, _) => _buildShell(),
    );
  }

  Widget _buildShell() {
    final pages = _buildCustomerPages();
    final tab = _shell.tab;
    final overlay = _shell.hasColoredHeader ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(statusBarColor: Colors.transparent),
      // Back của Android: tab khác Trang chủ thì về Trang chủ trước, ở Trang chủ mới thoát app.
      child: PopScope(
        canPop: tab == AppShellViewModel.tabHome,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _shell.setTab(AppShellViewModel.tabHome);
        },
        child: Scaffold(
          body: IndexedStack(index: tab, children: pages),
          bottomNavigationBar: AppBottomBar(currentIndex: tab, onTap: _onTabTap),
        ),
      ),
    );
  }

  Future<void> _onTabTap(int value) async {
    // Chỉ tab LỊCH ĐẶT bắt buộc đăng nhập; Cộng đồng và Tài khoản dùng được khi chưa đăng nhập.
    if (value == AppShellViewModel.tabBookings && !_session.isLoggedIn) {
      final success = await LoginGate.ensure(
        context,
        message: 'Đăng nhập để xem và quản lý lịch đặt sân của bạn.',
      );
      if (!mounted) return;
      // Chọn "Để sau" hoặc thoát đăng nhập thì giữ nguyên tab trước đó.
      if (success) _shell.setTab(value);
      return;
    }

    _shell.setTab(value);

    // Vào tab Lịch đặt / Tài khoản thì tải lại dữ liệu mới nhất (chỉ khi đã đăng nhập); Cộng đồng tự tải khi mở.
    if (value == AppShellViewModel.tabBookings) _history.loadMyBookings();
    if (value == AppShellViewModel.tabProfile) _session.refreshProfile();
  }
}
