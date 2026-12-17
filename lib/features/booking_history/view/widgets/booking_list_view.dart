import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorKind;
import 'package:badminton_app/features/booking_history/model/booking_history_model.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_actions.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_card.dart';
import 'package:badminton_app/features/booking_history/viewmodel/booking_history_viewmodel.dart';
import 'package:badminton_app/shared/network_error.dart';

/// Nội dung một tab của màn Lịch đặt: vòng xoay / thẻ lỗi + Thử lại / danh sách thẻ đơn (kéo xuống để tải lại).
/// Thứ tự đơn do backend quyết định (không sắp lại).
class BookingListView extends StatelessWidget {
  final BookingHistoryViewModel viewModel;
  final String loc;
  final BookingActions actions;

  const BookingListView({required this.viewModel, required this.loc, required this.actions, super.key});

  @override
  Widget build(BuildContext context) {
    const spinner = Center(child: CircularProgressIndicator());

    switch (viewModel.phaseFor(loc)) {
      case HistoryListPhase.loading:
        return spinner;
      case HistoryListPhase.error:
        return _errorView(
          kind: viewModel.errorKindFor(loc),
          message: viewModel.errorMessageFor(loc),
          onRetry: () => viewModel.loadFor(loc),
        );
      case HistoryListPhase.ready:
        break;
    }

    final items = viewModel.bookingsFor(loc);

    Widget body;
    if (items.isEmpty) {
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(30, 80, 30, 30),
            child: Column(
              children: [
                const Icon(Icons.event_busy, size: 48, color: Colors.grey),
                const SizedBox(height: 10),
                Text(
                  loc == BookingHistoryFilter.all
                      ? 'Chưa có lịch đặt sân.'
                      : 'Chưa có lịch đặt nào ở mục "${BookingHistoryFilter.labelOf(loc)}".',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      body = ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: items.length,
        itemBuilder: (context, index) => BookingCard(items[index], actions: actions),
      );
    }

    return RefreshIndicator(onRefresh: viewModel.pullRefresh, child: body);
  }

  /// Màn lỗi của danh sách: lỗi kết nối → thẻ chuẩn có Thử lại cho CẢ hai loại (Q15, riêng Lịch đặt);
  /// lỗi nghiệp vụ → thông báo của máy chủ + Thử lại. Kéo xuống vẫn tải lại được.
  Widget _errorView({
    required NetworkErrorKind? kind,
    required String message,
    required VoidCallback onRetry,
  }) {
    final Widget content = kind != null
        ? NetworkErrorNotice(kind: kind, showRetry: true, onRetry: onRetry)
        : Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.grey),
                const SizedBox(height: 10),
                Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                const SizedBox(height: 10),
                OutlinedButton(onPressed: onRetry, child: const Text('Thử lại')),
              ],
            ),
          );
    return RefreshIndicator(
      onRefresh: viewModel.pullRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 60),
        children: [content],
      ),
    );
  }
}
