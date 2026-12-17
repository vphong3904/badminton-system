import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/favorite_feedback.dart';
import 'package:badminton_app/shared/round_icon_button.dart';
import 'package:badminton_app/shared/venue_placeholder.dart';
import 'package:badminton_app/features/venue/viewmodel/venue_detail_viewmodel.dart';

/// Gallery ảnh đầu trang + các nút nổi (quay lại, yêu thích, chỉ đường).
class VenueGallery extends StatefulWidget {
  final VenueDetailViewModel vm;
  final Court court;
  final VoidCallback onOpenMap;

  const VenueGallery({super.key, required this.vm, required this.court, required this.onOpenMap});

  @override
  State<VenueGallery> createState() => _VenueGalleryState();
}

class _VenueGalleryState extends State<VenueGallery> {
  final _pageController = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final court = widget.court;
    final images = vm.images;
    final top = MediaQuery.of(context).padding.top;

    Widget content;
    if (vm.loading && images.isEmpty) {
      content = Container(color: AppTheme.mintSoft);
    } else if (images.isEmpty) {
      content = VenuePlaceholder(initials: court.initials, iconSize: 56);
    } else {
      content = PageView.builder(
        controller: _pageController,
        itemCount: images.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (_, i) => GestureDetector(
          onTap: () => openVenueFullscreen(context, images, i),
          child: Image.network(
            images[i],
            fit: BoxFit.cover,
            cacheWidth: 900,
            loadingBuilder: (_, child, p) =>
                p == null ? child : Container(color: AppTheme.mintSoft),
            errorBuilder: (_, _, _) =>
                VenuePlaceholder(initials: court.initials, iconSize: 56),
          ),
        ),
      );
    }

    return SizedBox(
      height: 230 + top,
      child: Stack(
        children: [
          Positioned.fill(child: content),
          Positioned(
            top: top + 8,
            left: 12,
            right: 12,
            child: Row(
              children: [
                RoundIconButton(
                  tooltip: 'Quay lại',
                  icon: Icons.arrow_back,
                  color: AppTheme.ink,
                  onTap: () => Navigator.maybePop(context),
                ),
                const Spacer(),
                _favoriteButton(),
                const SizedBox(width: 8),
                RoundIconButton(
                  tooltip: 'Chỉ đường',
                  icon: Icons.alt_route,
                  color: AppTheme.ink,
                  onTap: widget.onOpenMap,
                ),
              ],
            ),
          ),
          if (images.length > 1)
            Positioned(
              bottom: 10,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < images.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _page ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _page ? Colors.white : Colors.white70,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _favoriteButton() {
    final vm = widget.vm;
    return ListenableBuilder(
      listenable: vm.favoriteChanges,
      builder: (context, _) {
        final fav = vm.isFavorite;
        return RoundIconButton(
          tooltip: fav ? 'Bỏ yêu thích' : 'Thêm vào yêu thích',
          icon: fav ? Icons.favorite : Icons.favorite_border,
          color: fav ? AppTheme.danger : AppTheme.ink,
          onTap: () => toggleFavoriteWithFeedback(context, widget.court.id),
        );
      },
    );
  }
}

/// Xem ảnh toàn màn hình (vuốt giữa các ảnh, phóng to bằng hai ngón).
void openVenueFullscreen(BuildContext context, List<String> images, int start) {
  final index = ValueNotifier<int>(start);
  Navigator.of(context)
      .push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: images.length > 1
                  ? ValueListenableBuilder<int>(
                      valueListenable: index,
                      builder: (_, i, _) => Text('${i + 1}/${images.length}'),
                    )
                  : null,
            ),
            body: PageView(
              controller: PageController(initialPage: start),
              onPageChanged: (i) => index.value = i,
              children: [
                for (final url in images)
                  InteractiveViewer(
                    child: Image.network(
                      url,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Center(child: Icon(Icons.broken_image, color: Colors.white54)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      )
      .whenComplete(index.dispose);
}
