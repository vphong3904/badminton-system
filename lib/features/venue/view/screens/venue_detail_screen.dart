import 'package:flutter/material.dart';
import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorKind;
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/shared/map_launcher.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_about_section.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_bottom_bar.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_gallery.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_info_card.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_price_section.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_review_section.dart';
import 'package:badminton_app/features/venue/viewmodel/venue_detail_viewmodel.dart';

/// Chi tiết cơ sở (thiết kế riêng, không bắt chước app nào):
/// gallery ảnh → thẻ thông tin → Giới thiệu/Sân → BẢNG GIÁ → ĐÁNH GIÁ
/// → thanh "Đặt lịch" cố định ở đáy. Chỉ dùng màu xanh nhạt + trắng.
/// Spec: docs/agent/features/venue-detail/screens.md
///
/// Màn chỉ lắng nghe [VenueDetailViewModel] và hiện hộp thoại/SnackBar; từng mục nằm ở `view/widgets/venue_*.dart`.
class VenueDetailScreen extends StatefulWidget {
  final Court court;
  final VoidCallback onBook;

  const VenueDetailScreen({super.key, required this.court, required this.onBook});

  @override
  State<VenueDetailScreen> createState() => _VenueDetailScreenState();
}

class _VenueDetailScreenState extends State<VenueDetailScreen> {
  /// State + logic tải chi tiết/bảng giá/đánh giá/yêu thích — xem `VenueDetailViewModel`.
  late final VenueDetailViewModel _vm = VenueDetailViewModel(court: widget.court);
  bool _unavailableHandled = false;

  final _priceKey = GlobalKey();
  final _reviewKey = GlobalKey();
  final _infoKey = GlobalKey();

  Court get court => widget.court;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onVmChanged);
    _vm.init();
  }

  @override
  void dispose() {
    _vm.removeListener(_onVmChanged);
    _vm.dispose();
    super.dispose();
  }

  /// Máy chủ báo cơ sở ngừng hoạt động (404): báo rồi đóng màn (chỉ một lần).
  void _onVmChanged() {
    if (_vm.unavailable && !_unavailableHandled) {
      _unavailableHandled = true;
      _showUnavailable();
    }
  }

  Future<void> _showUnavailable() async {
    if (!mounted) return;
    await showInfoBox(
      context,
      title: 'Sân này tạm ngưng hoạt động',
      message: 'Cơ sở này hiện không nhận đặt sân. Bạn hãy chọn một sân khác nhé.',
      kind: MessageKind.warning,
      buttonLabel: 'Quay lại',
    );
    if (mounted) Navigator.pop(context);
  }

  /// Nút "Xem thêm" của danh sách bình luận.
  Future<void> _loadMoreReviews() async {
    final ok = await _vm.loadMoreReviews();
    if (ok || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(
        const SnackBar(duration: kBannerDuration, content: Text('Chưa tải thêm được bình luận, bạn thử lại sau nhé.')),
      );
  }

  void _openMap() =>
      MapLauncher.openMap(context, mapLink: _vm.mapLink, address: court.address);

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      alignment: 0.02,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _buildScaffold(),
    );
  }

  Widget _buildScaffold() {
    final networkError = _vm.networkError;
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              color: AppTheme.primaryColor,
              onRefresh: _vm.refreshAll,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  VenueGallery(vm: _vm, court: court, onOpenMap: _openMap),
                  KeyedSubtree(
                    key: _infoKey,
                    child: VenueInfoCard(
                      vm: _vm,
                      court: court,
                      onOpenMap: _openMap,
                      onScrollToReviews: () => _scrollTo(_reviewKey),
                    ),
                  ),
                  if (_vm.savedAtLabel != null && networkError != null)
                    SavedAtNote(_vm.savedAtLabel!),
                  if (networkError != null)
                    NetworkErrorNotice(
                      kind: networkError.networkKind!,
                      // Q15: lỗi máy chủ luôn có Thử lại; mất internet thì kéo xuống để thử lại.
                      showRetry: networkError.networkKind == NetworkErrorKind.server,
                      onRetry: () => _vm.load(force: true),
                    )
                  else if (_vm.failed)
                    VenueLoadErrorCard(onRetry: () => _vm.load(force: true)),
                  VenueQuickNav(
                    onInfo: () => _scrollTo(_infoKey),
                    onPrice: () => _scrollTo(_priceKey),
                    onReview: () => _scrollTo(_reviewKey),
                  ),
                  VenueAboutSection(vm: _vm),
                  const VenueAmenitiesSection(),
                  KeyedSubtree(
                    key: _priceKey,
                    child: VenuePriceSection(vm: _vm, court: court),
                  ),
                  KeyedSubtree(
                    key: _reviewKey,
                    child: VenueReviewSection(vm: _vm, court: court, onLoadMore: _loadMoreReviews),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          // Banner đỏ cố định đáy, chỉ có tiêu đề; mất cùng thẻ thông báo khi tải lại thành công (Q13).
          if (networkError != null)
            NetworkErrorBanner(
              title: networkError.networkTitle ?? networkError.message,
              safeArea: false,
            ),
          VenueBottomBar(court: court, onBook: widget.onBook),
        ],
      ),
    );
  }
}
