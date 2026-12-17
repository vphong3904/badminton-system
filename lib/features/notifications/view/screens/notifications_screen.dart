import 'package:flutter/material.dart';

import 'package:badminton_app/core/router/app_navigation.dart';
import 'package:badminton_app/core/router/notification_router.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/notifications/model/notification_model.dart';
import 'package:badminton_app/features/notifications/view/widgets/notification_tile.dart';
import 'package:badminton_app/features/notifications/viewmodel/notification_list_viewmodel.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/court_move_actions.dart';
import 'package:badminton_app/shared/network_error.dart';

/// Màn Thông báo: đặt lịch thành công, đơn được duyệt, yêu cầu hoàn tiền đã gửi,
/// chủ sân đã hoàn tiền, kết quả khiếu nại...
/// Chạm vào thông báo → [NotificationRouter] mở đúng đích (đơn / khiếu nại / cộng đồng / cơ sở).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final NotificationListViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = NotificationListViewModel()..start();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _open(AppNotification n) async {
    await _vm.markRead(n);
    if (!mounted) return;
    await NotificationRouter.open(context, NotificationRoute(type: n.type, refType: n.refType, refId: n.refId));
  }

  /// Khách đồng ý chuyển sân (G9.H).
  Future<void> _acceptMove(AppNotification n) async {
    final result = await _vm.acceptMove(n);
    if (result == null || !mounted) return;
    switch (result.status) {
      case MoveActionStatus.success:
        await showSuccessBox(context, title: 'Đã đồng ý chuyển sân', message: 'Bạn sẽ chơi ở sân mới theo thông báo của chủ sân.');
      case MoveActionStatus.connectionError:
        handleNetworkError(context, result.error!, onRetry: () => _acceptMove(n));
      case MoveActionStatus.failed:
        await showErrorBox(context, title: 'Chưa đồng ý được', message: result.message ?? 'Vui lòng thử lại.');
    }
  }

  /// Khách không đồng ý chuyển sân (G9.E6): app chỉ xác nhận, gọi API rồi hiển thị kết quả.
  Future<void> _rejectMove(AppNotification n) async {
    final bookingId = n.refId;
    if (bookingId == null || _vm.rejectingId != null) return;
    final window = _vm.ownerRefundWindow;
    final ok = await showConfirmBox(
      context,
      title: 'Từ chối chuyển sân?',
      message: 'Các buổi đã bị chủ sân chuyển sân sẽ bị huỷ. Nếu đã thanh toán, bạn được hoàn 100% ngay, '
          'không áp chính sách hoàn 24 giờ / 12 giờ; chủ sân có $window để chuyển khoản hoàn lại. '
          'Buổi nào chưa bị chuyển sân vẫn được giữ nguyên.',
      confirmLabel: 'Từ chối & huỷ',
      cancelLabel: 'Giữ sân mới',
      danger: true,
    );
    if (!ok || !mounted) return;

    final result = await _vm.rejectMove(n);
    if (result == null || !mounted) return;
    switch (result.status) {
      case MoveActionStatus.connectionError:
        handleNetworkError(context, result.error!, onRetry: () => _rejectMove(n));
        return;
      case MoveActionStatus.failed:
        await showErrorBox(context, title: 'Chưa từ chối được', message: result.message ?? 'Vui lòng thử lại.');
        return;
      case MoveActionStatus.success:
        break;
    }
    final reject = result.reject!;
    final detail = reject.refundAmount > 0
        ? 'Đơn đã được huỷ. Chủ sân sẽ hoàn lại ${formatMoney(reject.refundAmount)} (100%) cho bạn '
            'trong vòng $window. Quá hạn mà chưa nhận được tiền, bạn có thể bấm '
            '"Khiếu nại" ở đơn này.'
        : (reject.message ?? 'Đơn đã được huỷ.');
    await showSuccessBox(context, title: 'Đã từ chối chuyển sân', message: detail);
    if (!mounted) return;
    // Mời nhập TK nhận hoàn ngay (không bắt buộc; khách đóng được và bổ sung sau ở mục Lịch đặt).
    if (reject.canUpdateRefundAccount) {
      await CourtMoveActions.current.openRefundAccount(context, bookingId: bookingId, refundAmount: reject.refundAmount);
      if (!mounted) return;
    }
    Navigator.pop(context);
    AppNavigation.requestOpenBookingHistory(); // sang tab Lịch đặt và tải lại danh sách
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Thông báo'),
          actions: [
            if (_vm.hasUnread) TextButton(onPressed: _vm.markAllRead, child: const Text('Đọc tất cả')),
          ],
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    final items = _vm.items;
    if (_vm.loading) return const Center(child: CircularProgressIndicator());
    final netKind = _vm.netKind;
    if (netKind != null && items.isEmpty) {
      return NetworkErrorFrame(
        kind: netKind,
        child: NetworkErrorScroll(kind: netKind, onRefresh: _vm.load),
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
              Text(error, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              if (_vm.isSignedIn) OutlinedButton(onPressed: _vm.load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _vm.load,
        child: ListView(
          children: const [
            SizedBox(height: 140),
            Icon(Icons.notifications_none, size: 56, color: AppTheme.hintGrey),
            SizedBox(height: 10),
            Center(child: Text('Bạn chưa có thông báo nào.')),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _vm.load,
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final n = items[i];
          return NotificationTile(
            notification: n,
            onTap: () => _open(n),
            showMoveActions: _vm.canRejectMove(n),
            rejectingId: _vm.rejectingId,
            onAcceptMove: () => _acceptMove(n),
            onRejectMove: () => _rejectMove(n),
          );
        },
      ),
    );
  }
}
