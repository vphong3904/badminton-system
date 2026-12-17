import 'package:flutter/material.dart';
import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorKind, NetworkErrorMessages;
import 'package:badminton_app/features/favorites/viewmodel/favorites_viewmodel.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/favorite_feedback.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/venue_card.dart';

/// Danh sách sân yêu thích. [courts] là danh sách sân tải từ API (hoặc bản lưu khi mất mạng),
/// [onBook] mở chi tiết sân khi bấm vào thẻ.
///
/// G11.I6: mất mạng vẫn xem được danh sách + mở chi tiết từ bản lưu; vào màn là làm mới lại danh sách
/// (lỗi kết nối → dòng "Dữ liệu lưu lúc …" + banner đỏ đáy, không còn "giữ nguyên" lặng lẽ).
class FavoritesScreen extends StatefulWidget {
  final List<Court> courts;
  final ValueChanged<Court>? onBook;

  const FavoritesScreen({super.key, this.courts = const [], this.onBook});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  @override
  void initState() {
    super.initState();
    FavoritesViewModel.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final store = FavoritesViewModel.instance;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = widget.courts.where((c) => store.isFavorite(c.id)).toList();
        final errorKind = store.loadErrorKind;

        return Scaffold(
          backgroundColor: const Color(0xFFF1F9F4),
          appBar: AppBar(title: Text('Sân yêu thích (${items.length})')),
          // Banner đỏ cố định đáy chỉ có tiêu đề, mất cùng thẻ thông báo khi tải lại thành công (Q13).
          bottomNavigationBar: errorKind == null
              ? null
              : NetworkErrorBanner(title: NetworkErrorMessages.title(errorKind)),
          body: RefreshIndicator(
            onRefresh: store.load,
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (errorKind != null)
                        NetworkErrorNotice(
                          kind: errorKind,
                          showRetry: errorKind == NetworkErrorKind.server,
                          onRetry: store.load,
                        ),
                      const SizedBox(height: 60),
                      const Center(
                        child: Text(
                          '♡\nBạn chưa có sân yêu thích\nBấm vào biểu tượng tim trên thẻ sân để lưu.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, color: Colors.grey),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length + (errorKind != null ? 1 : 0),
                    separatorBuilder: (context, index) => const SizedBox(height: 14),
                    itemBuilder: (context, index) {
                      if (errorKind != null && index == 0) {
                        return Column(
                          children: [
                            NetworkErrorNotice(
                              kind: errorKind,
                              showRetry: errorKind == NetworkErrorKind.server,
                              onRetry: store.load,
                            ),
                            if (store.savedAtLabel != null) SavedAtNote(store.savedAtLabel!),
                          ],
                        );
                      }
                      final court = items[index - (errorKind != null ? 1 : 0)];
                      return VenueCard(
                        court: court,
                        onOpen: () => widget.onBook?.call(court),
                        isFavorite: store.isFavorite(court.id),
                        onToggleFavorite: () =>
                            toggleFavoriteWithFeedback(context, court.id),
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}
