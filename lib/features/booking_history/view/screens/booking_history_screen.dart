import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorMessages;
import 'package:badminton_app/features/booking_history/model/booking_history_model.dart';
import 'package:badminton_app/features/booking_history/view/booking_history_action_runner.dart';
import 'package:badminton_app/features/booking_history/view/booking_history_links.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_list_view.dart';
import 'package:badminton_app/features/booking_history/viewmodel/booking_history_viewmodel.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/square_buttons.dart';

/// Tab "Lịch đặt": 7 tab lọc, danh sách thẻ đơn, chi tiết đơn, hủy / thanh toán / đánh giá / check-in / khiếu nại.
/// State + logic ở [BookingHistoryViewModel]; hộp thoại và điều hướng ở [BookingHistoryActionRunner];
/// màn của feature khác (thanh toán, khiếu nại, đánh giá, check-in) mở qua [links].
class BookingHistoryScreen extends StatefulWidget {
  /// State + logic dùng chung do `AppShell` tạo và giữ (danh sách `tat_ca`, đếm đơn chờ thanh toán ở tab Tài khoản);
  /// màn không `dispose` nó. Các bộ lọc khác ViewModel tự tải theo từng tab.
  final BookingHistoryViewModel viewModel;

  /// Màn của feature khác do `AppShell` cấp (R10.3).
  final BookingHistoryLinks links;

  const BookingHistoryScreen({
    super.key,
    required this.viewModel,
    required this.links,
  });

  @override
  State<BookingHistoryScreen> createState() => _BookingHistoryScreenState();
}

class _BookingHistoryScreenState extends State<BookingHistoryScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  BookingHistoryViewModel get _vm => widget.viewModel;
  late final BookingHistoryActionRunner _actions;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_scheduleOpenPendingBooking); // danh sách tải xong → mở đơn đang chờ (G11.J9)
    _actions = BookingHistoryActionRunner(
      contextOf: () => context,
      isMounted: () => mounted,
      viewModel: _vm,
      links: widget.links,
      onCancelBooking: _vm.markCancelled,
    );
    _tabController = TabController(length: BookingHistoryFilter.tabs.length, vsync: this)
      ..addListener(_onTabChanged);
    _scheduleOpenPendingBooking(); // G11.J9
  }

  @override
  void dispose() {
    _vm.removeListener(_scheduleOpenPendingBooking);
    _tabController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    _vm.selectFilter(BookingHistoryFilter.tabs[_tabController.index].loc);
  }

  /// G11.J9: có đơn đang chờ mở (từ thông báo `payment_auto_cancelled`) và danh sách đã tải xong → mở chi tiết đơn đó.
  /// Gọi sau khung hình hiện tại để không mở hộp thoại giữa lúc đang dựng.
  void _scheduleOpenPendingBooking() {
    if (!_vm.hasPendingBooking) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final booking = _vm.takePendingBooking();
      if (booking != null) _actions.showDetail(booking);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final errorKind = _vm.visibleErrorKind;
        return squareButtons(context, Scaffold(
          backgroundColor: const Color(0xFFF1F9F4),

          // Chỉ có MỘT AppBar trong màn hình này.
          appBar: AppBar(
            title: const Text('Lịch sử đặt sân'),
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1F2937),
            elevation: 0,
            actions: [
              IconButton(
                tooltip: 'Khiếu nại của tôi',
                icon: const Icon(Icons.report_gmailerrorred),
                onPressed: _actions.openMyComplaints,
              ),
              IconButton(
                tooltip: 'Tải lại',
                icon: const Icon(Icons.refresh),
                onPressed: _vm.refreshAll,
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: const Color(0xFF2FA672),
              unselectedLabelColor: Colors.grey,
              indicatorColor: const Color(0xFF2FA672),
              tabs: [for (final f in BookingHistoryFilter.tabs) Tab(text: f.label)],
            ),
          ),

          body: TabBarView(
            controller: _tabController,
            children: [
              for (final f in BookingHistoryFilter.tabs)
                BookingListView(viewModel: _vm, loc: f.loc, actions: _actions),
            ],
          ),

          // Banner đỏ đáy đi cùng thẻ lỗi, không tự ẩn; mất khi tải lại thành công hoặc rời màn (Q13).
          bottomNavigationBar: errorKind == null
              ? null
              : NetworkErrorBanner(
                  title: NetworkErrorMessages.title(errorKind),
                  safeArea: false,
                ),
        ));
      },
    );
  }
}
