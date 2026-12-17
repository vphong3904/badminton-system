import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorMessages;
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/shared/app_bars.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/center_dialog.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/date_picker_dialog.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/shared/model/booking_model.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/features/booking/model/booking_cluster_model.dart';
import 'package:badminton_app/features/booking/model/schedule_model.dart';
import 'package:badminton_app/features/booking/view/screens/booking_confirm_screen.dart';
import 'package:badminton_app/features/booking/view/widgets/booking_bottom_bar.dart';
import 'package:badminton_app/features/booking/view/widgets/booking_grid.dart';
import 'package:badminton_app/features/booking/view/widgets/booking_header.dart';
import 'package:badminton_app/features/booking/view/widgets/booking_style.dart';
import 'package:badminton_app/features/booking/viewmodel/booking_confirm_viewmodel.dart';
import 'package:badminton_app/features/booking/viewmodel/booking_viewmodel.dart';

/// Màn "Đặt lịch ngày": bảng lịch trực quan, mỗi hàng là một sân con, mỗi cột
/// là một khung giờ. Người dùng chạm từng ô để chọn NHIỀU sân / NHIỀU khung giờ
/// trong MỘT ngày (G1.4): các ô liền nhau cùng sân tự gộp thành một cụm (mỗi cụm là
/// một đơn con ở backend, tất cả thanh toán một QR), rồi sang bước xác nhận.
///
/// State + logic ở [BookingViewModel]; màn này chỉ vẽ lưới, cuộn ngang và hiện SnackBar/hộp thoại.
class BookingScreen extends StatefulWidget {
  final Court court;
  final ValueChanged<Booking> onBooked;

  /// Mở màn thanh toán thay cho màn xác nhận (do `main.dart` cấp: feature đặt sân không import `payment`).
  final OpenPaymentScreen openPayment;

  /// Lưu SĐT vào tài khoản sau khi đặt (do `main.dart` cấp: feature đặt sân không import `profile`).
  final SaveAccountPhone saveAccountPhone;

  const BookingScreen({
    super.key,
    required this.court,
    required this.onBooked,
    required this.openPayment,
    required this.saveAccountPhone,
  });

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final ScrollController _hScroll = ScrollController();
  late final BookingViewModel _vm;
  int _handledScrollRequest = 0;

  @override
  void initState() {
    super.initState();
    _vm = BookingViewModel(venueId: widget.court.venueId, venueName: widget.court.name)
      ..onNotice = _toast
      ..addListener(_onVmChanged)
      ..init();
  }

  @override
  void dispose() {
    _vm
      ..removeListener(_onVmChanged)
      ..dispose();
    _hScroll.dispose();
    super.dispose();
  }

  /// ViewModel yêu cầu cuộn tới giờ hiện tại (sau khi tải lịch / đổi độ dài ô).
  void _onVmChanged() {
    if (_vm.scrollRequest == _handledScrollRequest) return;
    _handledScrollRequest = _vm.scrollRequest;
    _scrollToNow();
  }

  void _scrollToNow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _vm.schedule == null || !_hScroll.hasClients) return;
      final offset = _vm.nowColumnIndex * BookingStyle.cellWidth;
      _hScroll.jumpTo(offset.clamp(0.0, _hScroll.position.maxScrollExtent).toDouble());
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(SnackBar(duration: kBannerDuration, content: Text(message)));
  }

  void _onTapCell(CourtSchedule court, int start) {
    final message = _vm.tapCell(court, start);
    if (message != null) _toast(message);
  }

  // Chọn ngày / khung giờ

  Future<void> _pickDate() async {
    final picked = await showDatePickerDialog(context, initial: _vm.date);
    if (picked == null || !mounted) return;
    await _vm.changeDate(picked);
  }

  Future<void> _pickUnit() async {
    final choice = await showOptionDialog(
      context,
      title: 'Chọn khung giờ',
      options: const ['30 Phút', '60 Phút'],
      selected: '${_vm.unit} Phút',
    );
    final picked = choice == null ? null : int.tryParse(choice.split(' ').first);
    if (picked == null || !mounted) return;
    _vm.changeUnit(picked);
  }

  // Sang bước xác nhận

  Future<void> _goConfirm() async {
    final schedule = _vm.schedule;
    final proceed = _vm.prepareConfirm();
    if (schedule == null || !proceed.isOk) {
      final message = proceed.message;
      if (message != null) _toast(message);
      return;
    }

    final conflicts = await Navigator.push<List<ConflictCluster>>(
      context,
      MaterialPageRoute<List<ConflictCluster>>(
        builder: (_) => BookingConfirmScreen(
          court: widget.court,
          schedule: schedule,
          date: _vm.date,
          clusters: proceed.clusters,
          totalPrice: proceed.totalPrice,
          onBooked: widget.onBooked,
          openPayment: widget.openPayment,
          saveAccountPhone: widget.saveAccountPhone,
        ),
      ),
    );

    // Quay lại từ bước xác nhận/thanh toán: tải lại lịch cho đúng thực tế.
    // Có cụm bị trùng (409) thì giữ phần còn trống để khách sửa riêng các cụm đó.
    if (!mounted) return;
    final conflictList = conflicts ?? const <ConflictCluster>[];
    await _vm.load(keepSelection: conflictList.isNotEmpty);
    if (!mounted || conflictList.isEmpty) return;
    await _showConflicts(conflictList);
  }

  /// Báo đủ mọi cụm vừa bị đặt/khóa (backend trả `cacCumTrung`); các ô đó đã được bỏ khỏi phần chọn.
  Future<void> _showConflicts(List<ConflictCluster> conflicts) {
    return showInfoBox(
      context,
      title: 'Có khung giờ vừa không còn trống',
      message: 'Các khung giờ sau vừa được đặt hoặc bị khóa. Bạn chọn lại riêng các khung này, '
          'những khung còn trống vẫn được giữ nguyên lựa chọn.',
      kind: MessageKind.warning,
      buttonLabel: 'Chọn lại',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in conflicts)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '• ${item.courtName}, ${formatHourLabel(item.startMinute)} - '
                '${formatHourLabel(item.endMinute)}'
                '${item.reason == 'locked' ? ' (sân bị khóa)' : ' (đã có người đặt)'}',
                style: const TextStyle(fontSize: 14),
              ),
            ),
        ],
      ),
    );
  }

  // Giao diện

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: _vm, builder: (context, _) => _buildScaffold());
  }

  Widget _buildScaffold() {
    final schedule = _vm.schedule;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: appBarXanh(
        title: const Text('Đặt lịch ngày'),
        actions: [
          IconButton(
            tooltip: 'Tải lại lịch',
            onPressed: _vm.loading ? null : _vm.load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: BookingSelector(
                      label: 'Chọn ngày:',
                      value: formatDate(_vm.date),
                      icon: Icons.calendar_month,
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: BookingSelector(
                      label: 'Chọn khung giờ:',
                      value: '${_vm.unit} Phút',
                      icon: Icons.access_time,
                      onTap: _pickUnit,
                    ),
                  ),
                ],
              ),
            ),
            if (schedule != null) BookingRuleNotice(minMinutes: schedule.minMinutes),
            const BookingLegend(),
            const SizedBox(height: 8),
            const Divider(height: 1, color: BookingStyle.lineColor),
            Expanded(child: _buildBody()),
            BookingBottomBar(
              summary: _vm.summary,
              minMinutes: schedule?.minMinutes ?? 0,
              onClear: _vm.clearSelection,
              onConfirm: _goConfirm,
            ),
            if (_vm.netKind != null && !_vm.loading)
              NetworkErrorBanner(title: NetworkErrorMessages.title(_vm.netKind!), safeArea: false),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_vm.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final netKind = _vm.netKind;
    if (netKind != null) {
      return ListView(
        padding: const EdgeInsets.only(top: 40),
        children: [
          NetworkErrorNotice(kind: netKind, showRetry: true, onRetry: _vm.load),
        ],
      );
    }

    final error = _vm.error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 44, color: Colors.black38),
              const SizedBox(height: 12),
              Text(error, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _vm.load,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    final schedule = _vm.schedule;
    if (schedule == null) return const SizedBox.shrink();
    if (schedule.courts.isEmpty) {
      return const Center(child: Text('Cơ sở này chưa có sân đang hoạt động.'));
    }
    return BookingGrid(
      vm: _vm,
      schedule: schedule,
      hScroll: _hScroll,
      onTapCell: _onTapCell,
    );
  }
}
