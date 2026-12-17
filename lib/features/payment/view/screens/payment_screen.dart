import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorMessages;
import 'package:badminton_app/core/router/app_navigation.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/model/payment_model.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_bottom_bar.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_cancelled_view.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_message_view.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_open_view.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_paid_view.dart';
import 'package:badminton_app/features/payment/viewmodel/payment_viewmodel.dart';
import 'package:badminton_app/shared/app_bars.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/complaint_button.dart';
import 'package:badminton_app/shared/confirm_dialog.dart';
import 'package:badminton_app/shared/model/booking_model.dart';
import 'package:badminton_app/shared/model/booking_payment_update.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/square_buttons.dart';
import 'package:badminton_app/shared/status_banner.dart';

/// Mở form khiếu nại của đơn [bookingId]; trả true khi đã gửi (do `main.dart`/màn lịch đặt cấp, vì thanh toán không import `complaint`).
typedef OpenComplaintSheet = Future<bool> Function(
  BuildContext context, {
  required int bookingId,
  required String venueName,
});

/// Mở form nhập tài khoản nhận hoàn của đơn [bookingId] (do `main.dart`/màn lịch đặt cấp, vì thanh toán không import `history`).
typedef OpenRefundAccountSheet = Future<bool> Function(
  BuildContext context, {
  required int bookingId,
  required int refundAmount,
});

/// Màn "Thanh toán": đếm ngược giữ chỗ, mã QR chuyển khoản, gửi ảnh chuyển khoản.
///
/// Luồng: quét QR chuyển khoản → chụp màn hình → chọn ảnh → "Kiểm tra thanh toán"
/// (gửi ảnh, backend tự đính mã đơn / tên / SĐT / số tiền) → trạng thái "đợi xác nhận".
/// Đơn chỉ thành công khi chủ sân xác nhận; bị từ chối thì khách thấy lý do và gửi lại.
/// Dữ liệu tiền / QR / trạng thái lấy từ backend (`hoa-don-nhap`), làm mới mỗi 5 giây — xem [PaymentViewModel].
class PaymentScreen extends StatefulWidget {
  final Booking booking;
  final BookingPaymentUpdate? onPaymentUpdate;

  /// Mở form khiếu nại / form tài khoản nhận hoàn (feature khác sở hữu, truyền vào qua callback).
  final OpenComplaintSheet openComplaint;
  final OpenRefundAccountSheet openRefundAccount;

  /// true khi vừa đặt sân xong (màn này thay thế màn xác nhận đặt). Khi đó Back
  /// sẽ không quay về bảng chọn giờ mà hỏi người dùng có muốn thanh toán sau không.
  final bool fromBooking;

  const PaymentScreen({
    super.key,
    required this.booking,
    required this.openComplaint,
    required this.openRefundAccount,
    this.onPaymentUpdate,
    this.fromBooking = false,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> with WidgetsBindingObserver {
  late final PaymentViewModel _vm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // G11.J8.5: resume → tải lại hóa đơn
    _vm = PaymentViewModel(booking: widget.booking, onPaymentUpdate: widget.onPaymentUpdate)..start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _vm.refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    _vm.onAppResumed();
  }

  void _snack(String message, {MessageKind kind = MessageKind.info}) {
    if (!mounted) return;
    showAppToast(context, message, kind: kind);
  }

  void _backToStart() {
    // G11.F8 (UC-06): về đúng màn gốc `AppShell` (route tên 'shell', giữ nguyên vị trí cuộn trang chủ), không dựng lại.
    Navigator.of(context).popUntil((route) => route.isFirst || route.settings.name == 'shell');
  }

  Future<void> _confirmLeave() async {
    final leave = await showConfirmDialog(
      context,
      title: 'Thanh toán sau nhé?',
      message: 'Sân vẫn được giữ cho bạn trong thời gian quy định. '
          'Bạn có thể quay lại thanh toán bất cứ lúc nào trong mục Lịch đặt.',
      confirmLabel: 'Để sau',
      cancelLabel: 'Ở lại thanh toán',
    );
    if (leave && mounted) _backToStart();
  }

  // Hành động

  Future<void> _pickImage() async {
    switch (await _vm.pickImage()) {
      case ProofPickStatus.picked || ProofPickStatus.cancelled:
        break;
      case ProofPickStatus.badFormat:
        _snack('Bạn hãy chọn ảnh định dạng JPG hoặc PNG nhé.', kind: MessageKind.warning);
      case ProofPickStatus.tooLarge:
        _snack('Ảnh hơi nặng, bạn hãy chọn ảnh dưới 5MB nhé.', kind: MessageKind.warning);
      case ProofPickStatus.noPermission:
        _snack(
          'Ứng dụng chưa được phép xem ảnh của bạn. Hãy cấp quyền truy cập ảnh trong Cài đặt rồi thử lại.',
          kind: MessageKind.warning,
        );
    }
  }

  Future<void> _checkPayment() async {
    final result = await _vm.checkPayment();
    if (!mounted) return;
    switch (result.status) {
      case PaymentCheckStatus.ignored || PaymentCheckStatus.refreshed:
        break;
      case PaymentCheckStatus.missingImage:
        _snack(
          'Bạn chưa chọn ảnh chuyển khoản. Hãy tải ảnh biên lai lên để chủ sân xác nhận nhé.',
          kind: MessageKind.warning,
        );
      case PaymentCheckStatus.uploadLimit:
        _snack(result.message ?? '', kind: MessageKind.warning);
      case PaymentCheckStatus.connectionError:
        showNetworkErrorBanner(context, result.error!);
      case PaymentCheckStatus.uploadFailed:
        _snack(result.message ?? '', kind: MessageKind.danger);
      case PaymentCheckStatus.stillWaiting:
        _snack('Chủ sân chưa xác nhận khoản chuyển của bạn. Bạn chờ thêm chút nhé.');
      case PaymentCheckStatus.sent:
        // Gửi ảnh xong luôn báo đặt lịch thành công (chủ sân sẽ duyệt sau); đóng thì sang tab Lịch đặt.
        await showSuccessBox(
          context,
          title: 'Đã giữ chỗ, chờ xác nhận',
          message: 'Sân đã được giữ cho bạn, đơn đang chờ chủ sân xác nhận thanh toán. '
              '${result.confirmNotice} Bạn theo dõi trong mục Lịch đặt.',
          buttonLabel: 'Đóng',
        );
        if (!mounted) return;
        _backToStart();
        AppNavigation.requestOpenBookingHistory(); // về tab Lịch đặt
    }
  }

  /// Hộp thông tin khi bấm Hủy lúc đơn đã gửi ảnh và đang chờ chủ sân duyệt (G11.F7/G1): không gọi API hủy,
  /// mời khách liên hệ chủ sân (nêu cả số phụ nếu có, Q5).
  Future<void> _showCannotCancelInfo({String? phone, String? phone2}) {
    final lines = <String>[
      'Bạn đã gửi ảnh chuyển khoản vui lòng liên hệ chủ sân để được hủy',
      if (phone != null && phone.isNotEmpty) 'Số điện thoại chủ sân: $phone',
      if (phone2 != null && phone2.isNotEmpty) 'Số điện thoại phụ: $phone2',
    ];
    // Giống hệt hộp ở màn Lịch đặt (booking_history_screen): icon xanh (MessageKind.info), tiêu đề + nhãn SĐT như nhau.
    return showInfoBox(
      context,
      title: 'Chưa thể hủy lịch đặt',
      message: lines.join('\n'),
      buttonLabel: 'Đóng',
    );
  }

  /// G11.F5 (UC-04): hủy lịch đặt khi CHƯA gửi ảnh. Hỏi "Có/Không"; thành công thì KHÔNG thoát màn mà hiện banner
  /// đỏ "Bạn đã hủy lịch đặt".
  Future<void> _cancelBooking() async {
    if (!_vm.canStartCancel) return;
    final confirmed = await showConfirmBox(
      context,
      title: 'Bạn có chắc chắn muốn hủy lịch đặt',
      message: 'Toàn bộ các khung giờ trong lần đặt này sẽ được hủy và nhả lại cho người khác. '
          'Bạn chưa thanh toán nên không mất khoản phí nào.',
      confirmLabel: 'Có',
      cancelLabel: 'Không',
      kind: MessageKind.warning, // cùng kiểu icon với hộp xác nhận hủy ở màn Lịch đặt
      danger: true,
    );
    if (!confirmed || !mounted) return;

    final result = await _vm.cancelBooking();
    if (!mounted) return;
    switch (result.status) {
      case PaymentCancelStatus.cancelled || PaymentCancelStatus.ignored:
        break;
      case PaymentCancelStatus.paymentConfirming:
        await _showCannotCancelInfo(phone: result.ownerPhone, phone2: result.ownerPhone2);
        _vm.refresh();
      case PaymentCancelStatus.connectionError:
        showNetworkErrorBanner(context, result.error!);
      case PaymentCancelStatus.failed:
        _snack(result.message ?? '', kind: MessageKind.warning);
        _vm.refresh();
      case PaymentCancelStatus.unexpected:
        _snack('Chưa hủy được lịch đặt. Vui lòng thử lại.', kind: MessageKind.danger);
    }
  }

  Future<void> _downloadQr(Invoice invoice) async {
    switch (await _vm.downloadQr(payload: invoice.qrPayload, url: invoice.qrUrl)) {
      case QrSaveStatus.ignored:
        break;
      case QrSaveStatus.saved:
        _snack('Đã lưu mã QR vào thư viện ảnh của bạn.', kind: MessageKind.success);
      case QrSaveStatus.noImage:
        _snack('Chưa lấy được ảnh mã QR, bạn thử lại sau nhé.', kind: MessageKind.warning);
      case QrSaveStatus.noPermission:
        _snack('Bạn cần cho phép ứng dụng lưu ảnh vào thư viện để tải mã QR.', kind: MessageKind.warning);
      case QrSaveStatus.failed:
        _snack('Chưa lưu được ảnh mã QR, bạn thử lại sau nhé.', kind: MessageKind.warning);
    }
  }

  // Khiếu nại: cả app chỉ có MỘT nút + MỘT form (khách chọn lý do trong form), nằm cạnh nút chính ở đáy màn hình.
  Future<void> _openComplaint() async {
    final bookingId = widget.booking.apiId;
    if (bookingId == null) {
      _snack('Đơn này chưa được ghi nhận nên chưa thể khiếu nại.', kind: MessageKind.warning);
      return;
    }
    final sent = await widget.openComplaint(
      context,
      bookingId: bookingId,
      venueName: widget.booking.court.name,
    );
    if (!mounted || !sent) return;
    _vm.markComplained(); // G11.K9: tải lại đơn → cờ khiếu nại từ máy chủ, nút chuyển "Đã khiếu nại"
  }

  Widget _complaintButton({double? height}) {
    final sent = !_vm.canFileComplaint;
    return ComplaintButton(
      label: sent ? 'Đã khiếu nại' : 'Khiếu nại',
      height: height,
      onPressed: sent ? null : _openComplaint,
    );
  }

  /// Nút khiếu nại nằm NGAY TRÊN banner của đơn đã hủy. Admin từ chối thay chủ sân (`nguoiHuy=='admin'`) thì không có nút
  /// Còn lại luôn là cùng một nút "Khiếu nại"; đã gửi khiếu nại → nút xám "Đã khiếu nại".
  Widget? _cancelComplaintAction(Invoice invoice) {
    if (invoice.nguoiHuy == 'admin') return null;
    return _complaintButton(height: 44);
  }

  // Giao diện

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final invoice = _vm.invoice;
        final isOpen = invoice != null && invoice.isOpen;
        final bannerMessage = _vm.cancelBannerMessage;
        final askBeforeLeave = _vm.shouldAskBeforeLeave(fromBooking: widget.fromBooking);

        return PopScope(
          canPop: !askBeforeLeave,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _confirmLeave();
          },
          child: squareButtons(
            context,
            Scaffold(
              backgroundColor: const Color(0xFFF5F6F7),
              appBar: appBarXanh(title: const Text('Thanh toán')),
              body: _buildBody(invoice),
              bottomNavigationBar: (invoice == null && _vm.netKind != null && !_vm.loading)
                  ? NetworkErrorBanner(title: NetworkErrorMessages.title(_vm.netKind!))
                  : bannerMessage != null
                  ? StatusBanner(
                      message: bannerMessage,
                      above: invoice == null ? null : _cancelComplaintAction(invoice),
                    )
                  : (isOpen ? _buildBottomBar(invoice) : null),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(Invoice? invoice) {
    if (_vm.loading) return const Center(child: CircularProgressIndicator());

    if (invoice == null && _vm.netKind != null) {
      return ListView(
        padding: const EdgeInsets.only(top: 60),
        children: [
          NetworkErrorNotice(kind: _vm.netKind!, showRetry: true, onRetry: _vm.retry),
        ],
      );
    }

    if (invoice == null) {
      return PaymentMessageView(
        icon: Icons.cloud_off,
        title: 'Không tải được thông tin thanh toán',
        message: _vm.error ?? 'Vui lòng thử lại.',
        buttonLabel: 'Thử lại',
        onPressed: _vm.retry,
      );
    }

    if (_vm.cancelBannerMessage != null) {
      return PaymentCancelledView(
        booking: widget.booking,
        invoice: invoice,
        cancelledByMe: _vm.cancelledByMe,
        showRefundDue: _vm.showRefundDue(invoice),
        refundAmount: _vm.refundDueAmount(invoice),
        onBack: _backToStart,
        onOpenRefundAccount: (amount) async {
          await widget.openRefundAccount(context, bookingId: invoice.bookingId, refundAmount: amount);
        },
      );
    }
    if (invoice.isPaid) {
      return PaymentPaidView(
        booking: widget.booking,
        invoice: invoice,
        complaintButton: _complaintButton,
        onDone: _backToStart,
      );
    }
    if (invoice.isCancelled) {
      return PaymentMessageView(
        icon: Icons.cancel_outlined,
        title: 'Đơn đã bị hủy',
        message: 'Đơn đặt sân này đã được hủy nên không thể thanh toán nữa.',
        buttonLabel: 'Quay lại',
        onPressed: _backToStart,
        complaintButton: _complaintButton(),
      );
    }
    if (invoice.isExpired) {
      return PaymentMessageView(
        icon: Icons.timer_off_outlined,
        title: 'Đã hủy do quá giờ thanh toán',
        message: invoice.paymentStatus == 'late_payment'
            ? 'Thời gian giữ chỗ đã hết trước khi chủ sân xác nhận khoản chuyển của bạn. '
                'Nếu bạn đã chuyển khoản, hãy bấm "Khiếu nại" để quản trị viên hỗ trợ hoàn tiền.'
            : 'Rất tiếc, sân không còn được giữ cho bạn. Bạn hãy đặt lại khung giờ khác nhé.',
        buttonLabel: 'Quay lại',
        onPressed: _backToStart,
        complaintButton: _complaintButton(),
      );
    }
    return PaymentOpenView(
      vm: _vm,
      invoice: invoice,
      onPickImage: _pickImage,
      onDownloadQr: () => _downloadQr(invoice),
    );
  }

  Widget _buildBottomBar(Invoice invoice) {
    return PaymentBottomBar(
      invoice: invoice,
      checking: _vm.checking,
      cancelling: _vm.cancelling,
      hasPickedImage: _vm.hasPickedImage,
      onCheck: _checkPayment,
      onCancel: _cancelBooking,
      // Đã gửi ảnh chờ chủ sân duyệt → chỉ mở hộp hướng dẫn liên hệ chủ sân, KHÔNG gọi API hủy.
      onCannotCancel: () => _showCannotCancelInfo(phone: invoice.ownerPhone, phone2: invoice.ownerPhone2),
    );
  }
}
