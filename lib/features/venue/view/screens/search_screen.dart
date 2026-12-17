import 'package:flutter/material.dart';

import 'package:badminton_app/shared/favorite_feedback.dart';
import 'package:badminton_app/shared/favorite_source.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/location_service.dart';
import 'package:badminton_app/features/venue/view/screens/availability_filter_screen.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/venue_tile.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/features/venue/viewmodel/search_viewmodel.dart';

/// Trang Tìm Sân.
/// Chỉ hỗ trợ tìm kiếm sân cầu lông.
class SearchScreen extends StatefulWidget {
  final List<Court> courts;
  final ValueChanged<Court> onBook;

  const SearchScreen({super.key, required this.courts, required this.onBook});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();

  /// State + logic tìm kiếm (từ khoá, bộ lọc lịch trống, GPS, kết quả) — xem `SearchViewModel`.
  late final SearchViewModel _vm = SearchViewModel(courts: widget.courts);

  @override
  void didUpdateWidget(covariant SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _vm.syncCourts(widget.courts);
  }

  @override
  void dispose() {
    _vm.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _showMessage(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(SnackBar(duration: kBannerDuration, content: Text(text), action: action));
  }

  /// Bật/tắt GPS. Chỉ xin quyền + lấy vị trí ở lần bật đầu tiên.
  Future<void> _toggleGps() async {
    final outcome = await _vm.toggleGps();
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

  // MỞ BỘ LỌC

  Future<void> _openAvailability() async {
    final result = await openAvailabilityFilter(context, initial: _vm.availability);

    if (!mounted || result == null) {
      return;
    }

    _vm.applyAvailability(result);
  }

  // XÓA TỪ KHÓA

  void _clearSearch() {
    _searchController.clear();
    _vm.setKeyword('');
  }

  Widget _gpsChip({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppTheme.primaryColor : AppTheme.mintSoft,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _vm.locating ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppTheme.primaryColor,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppTheme.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // BUILD

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _buildBody(),
    );
  }

  Widget _buildBody() {
    final results = _vm.results;
    final availability = _vm.availability;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      children: [
        const Text(
          'Tìm Sân',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppTheme.ink,
          ),
        ),

        const SizedBox(height: 10),

        // THANH TÌM KIẾM VÀ NÚT LỌC
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                maxLength: 100,
                onChanged: _vm.setKeyword,
                decoration: InputDecoration(
                  isDense: true,
                  counterText: '',
                  hintText: 'Tìm theo tên sân hoặc khu vực',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Xóa từ khóa',
                          icon: const Icon(Icons.close),
                          onPressed: _clearSearch,
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(13),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(13),
                    borderSide: const BorderSide(color: AppTheme.fieldBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(13),
                    borderSide: const BorderSide(
                      color: AppTheme.primaryColor,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 10),

            // NÚT LỌC SÂN.
            Material(
              color: AppTheme.primaryColor,
              borderRadius: BorderRadius.circular(13),
              child: InkWell(
                borderRadius: BorderRadius.circular(13),
                onTap: _openAvailability,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      if (!availability.isEmpty)
                        Positioned(
                          top: 9,
                          right: 9,
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),

        // HIỂN THỊ BỘ LỌC ĐANG ÁP DỤNG
        if (!availability.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 0, 0, 0),
              decoration: BoxDecoration(
                color: AppTheme.mintSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      availability.summary,
                      style: const TextStyle(color: AppTheme.ink, fontSize: 13),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Xóa bộ lọc',
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: _vm.clearAvailability,
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 10),

        // NÚT GPS (bật/tắt): hiện khoảng cách + xếp từ gần tới xa
        Row(
          children: [
            _gpsChip(
              icon: Icons.near_me_rounded,
              label: 'Sân gần tôi',
              selected: _vm.gpsOn,
              onTap: _toggleGps,
            ),
            if (_vm.locating) ...[
              const SizedBox(width: 10),
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),

        const SizedBox(height: 10),

        // TIÊU ĐỀ KẾT QUẢ
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Danh sách sân cầu lông',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Text(
              _vm.searching ? '' : '${results.length} sân',
              style: const TextStyle(
                color: AppTheme.hintGrey,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        // DANH SÁCH KẾT QUẢ
        if (_vm.searching)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(
              child: CircularProgressIndicator(color: AppTheme.primaryColor),
            ),
          )
        else if (_vm.searchError != null)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                const Icon(Icons.cloud_off, size: 44, color: AppTheme.hintGrey),
                const SizedBox(height: 10),
                Text(_vm.searchError!, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _vm.runSearch,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                  ),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ],
            ),
          )
        else if (results.isEmpty)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Column(
              children: [
                Icon(Icons.search_off, size: 44, color: AppTheme.hintGrey),
                SizedBox(height: 10),
                Text(
                  'Không tìm thấy sân phù hợp.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 6),
                Text(
                  'Thử nhập tên sân hoặc khu vực khác, '
                  'hoặc xóa bộ lọc đang áp dụng.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.hintGrey),
                ),
              ],
            ),
          )
        else
          ...results.map(
            (court) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ListenableBuilder(
                listenable: FavoriteSource.current,
                builder: (context, _) => VenueTile(
                  court: court,
                  onOpen: () => widget.onBook(court),
                  isFavorite: FavoriteSource.current.isFavorite(court.id),
                  onToggleFavorite: () =>
                      toggleFavoriteWithFeedback(context, court.id),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
