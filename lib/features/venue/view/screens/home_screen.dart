import 'package:flutter/material.dart';
import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorKind, NetworkErrorMessages;
import 'package:badminton_app/shared/favorite_feedback.dart';
import 'package:badminton_app/shared/favorite_source.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/core/utils/location_service.dart';
import 'package:badminton_app/core/session/authenticate_callback.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/venue_card.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/features/venue/view/widgets/home_header.dart';
import 'package:badminton_app/features/venue/view/widgets/home_palette.dart';
import 'package:badminton_app/features/venue/view/widgets/home_search_bar.dart';
import 'package:badminton_app/features/venue/view/widgets/home_sections.dart';
import 'package:badminton_app/features/venue/viewmodel/home_viewmodel.dart';

/// Trang chủ: header, thanh tìm kiếm, "Sân gần tôi", danh sách thẻ sân.
/// Màn chỉ lắng nghe [HomeViewModel] và hiện SnackBar/hộp thoại; từng khối nằm ở `view/widgets/home_*.dart`.

class HomeScreen extends StatefulWidget {
  /// State + logic dùng chung do `AppShell` tạo và giữ (danh sách cơ sở còn dùng ở Tìm kiếm, Yêu thích...);
  /// màn không `dispose` nó.
  final HomeViewModel viewModel;

  final VoidCallback onOpenSearch;
  final ValueChanged<Court> onBook;

  final String? loggedInEmail;
  final String? loggedInName;
  final String? loggedInPhone;

  final AuthenticateCallback onAuthenticate;
  final VoidCallback onLogout;

  /// Bấm chuông: mở màn Thông báo (AppShell yêu cầu đăng nhập nếu cần).
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenChats;

  const HomeScreen({
    super.key,
    required this.viewModel,
    required this.onOpenSearch,
    required this.onBook,
    required this.loggedInEmail,
    required this.loggedInName,
    required this.loggedInPhone,
    required this.onAuthenticate,
    required this.onLogout,
    required this.onOpenNotifications,
    required this.onOpenChats,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // G11.F8 (UC-06): giữ vị trí cuộn trang chủ khi khách đặt sân xong rồi quay lại (Back / popUntil về AppShell).
  final ScrollController _scrollController = ScrollController();

  HomeViewModel get _vm => widget.viewModel;

  /// Tải lại danh sách (nút "Thử lại" và kéo để làm mới).
  Future<void> _refresh() => _vm.loadCourts(force: true);

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _showMessage(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(SnackBar(duration: kBannerDuration, content: Text(text), action: action));
  }

  /// Nút định vị: xin quyền → lấy vị trí → sắp xếp sân theo khoảng cách.
  /// [sort] = true: chip "Sân gần tôi" (xếp gần → xa). false: nút GPS, chỉ hiện khoảng cách.
  Future<void> _findNearby({bool sort = true}) async {
    final outcome = await _vm.findNearby(sort: sort);
    if (outcome == null) return;
    final error = outcome.locationError;
    _showMessage(
      outcome.message,
      action: error == null
          ? null
          : error.openAppSettings
              ? SnackBarAction(
                  label: 'Cài đặt',
                  onPressed: LocationService.openAppSettings,
                )
              : error.openLocationSettings
                  ? SnackBarAction(
                      label: 'Bật GPS',
                      onPressed: LocationService.openLocationSettings,
                    )
                  : null,
    );
  }

  bool get _isLoggedIn =>
      widget.loggedInEmail != null && widget.loggedInEmail!.isNotEmpty;

  // XÁC NHẬN ĐĂNG XUẤT

  Future<void> _confirmLogout() async {
    final confirmed = await showConfirmBox(
      context,
      title: 'Bạn muốn đăng xuất?',
      message: 'Bạn sẽ cần đăng nhập lại để đặt sân và xem lịch đặt của mình.',
      confirmLabel: 'Đăng xuất',
      cancelLabel: 'Ở lại',
      danger: true,
    );

    if (confirmed && mounted) {
      widget.onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _buildBody(),
    );
  }

  Widget _buildBody() {
    final activeCourts = _vm.courts;

    return Scaffold(
      backgroundColor: HomePalette.background,
      // Banner đỏ cố định đáy chỉ có tiêu đề; mất cùng thẻ thông báo khi tải lại thành công (Q13).
      bottomNavigationBar: _vm.courtsNetworkKind == null
          ? null
          : NetworkErrorBanner(
              title: NetworkErrorMessages.title(_vm.courtsNetworkKind!),
              safeArea: false,
            ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        edgeOffset: 40,
        child: CustomScrollView(
          key: const PageStorageKey<String>('home-scroll'),
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: HomeHeader(
                dateLabel: _vm.currentDateLabel,
                isLoggedIn: _isLoggedIn,
                loggedInName: widget.loggedInName,
                loggedInEmail: widget.loggedInEmail,
                onAuthenticate: widget.onAuthenticate,
                onConfirmLogout: _confirmLogout,
                onOpenNotifications: widget.onOpenNotifications,
                onOpenChats: widget.onOpenChats,
              ),
            ),
            SliverToBoxAdapter(
              child: HomeSearchBar(
                onOpenSearch: widget.onOpenSearch,
                nearbyActive: _vm.nearbyActive,
                locating: _vm.locating,
                onLocate: () => _findNearby(sort: false),
              ),
            ),
            // "Sân gần tôi" = cùng chức năng nút định vị, nhưng xếp gần → xa.
            SliverToBoxAdapter(child: HomeQuickSearch(onNearby: _findNearby)),
            const SliverToBoxAdapter(child: HomeSportBanner()),
            SliverToBoxAdapter(
              child: HomeSectionTitle(
                count: activeCourts.length,
                nearbyActive: _vm.nearbyActive,
                sortNearby: _vm.sortNearby,
                onClearNearby: _vm.clearNearby,
                onOpenSearch: widget.onOpenSearch,
              ),
            ),
            ..._courtSlivers(activeCourts),
          ],
        ),
      ),
    );
  }

  /// Thẻ lỗi/ghi chú bản lưu + (đang tải | lỗi | rỗng | danh sách thẻ sân).
  List<Widget> _courtSlivers(List<Court> activeCourts) {
    const green = HomePalette.green;
    return [
      // Lỗi kết nối: nút/vòng tải lại biến thành thẻ thông báo ở đầu danh sách (Q13, G11.I9).
      // Lỗi mất internet: không có nút (kéo xuống để thử lại, Q15); lỗi máy chủ: có Thử lại.
      if (_vm.courtsNetworkKind != null && !_vm.loadingCourts)
        SliverToBoxAdapter(
          child: NetworkErrorNotice(
            kind: _vm.courtsNetworkKind!,
            showRetry: _vm.courtsNetworkKind == NetworkErrorKind.server,
            onRetry: _refresh,
          ),
        ),
      if (_vm.courtsNetworkKind != null &&
          _vm.courtsSavedAtLabel != null &&
          activeCourts.isNotEmpty)
        SliverToBoxAdapter(child: SavedAtNote(_vm.courtsSavedAtLabel!)),

      if (_vm.loadingCourts && activeCourts.isEmpty)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator(color: green)),
          ),
        )
      else if (_vm.courtsError != null && activeCourts.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              children: [
                const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
                const SizedBox(height: 12),
                Text(_vm.courtsError!, textAlign: TextAlign.center),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _refresh,
                  style: FilledButton.styleFrom(backgroundColor: green),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        )
      else if (_vm.courtsNetworkKind != null && activeCourts.isEmpty)
        const SliverToBoxAdapter(child: SizedBox(height: 120))
      else if (activeCourts.isEmpty)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(30),
            child: Center(
              child: Text(
                'Hiện chưa có sân cầu lông đang hoạt động.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 25),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final court = activeCourts[index];

              return Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: ListenableBuilder(
                  listenable: FavoriteSource.current,
                  builder: (context, _) => VenueCard(
                    court: court,
                    onOpen: () => widget.onBook(court),
                    isFavorite: FavoriteSource.current.isFavorite(court.id),
                    onToggleFavorite: () =>
                        toggleFavoriteWithFeedback(context, court.id),
                  ),
                ),
              );
            }, childCount: activeCourts.length),
          ),
        ),
    ];
  }
}
