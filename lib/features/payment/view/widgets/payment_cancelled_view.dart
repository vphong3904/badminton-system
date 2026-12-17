import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_common.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_order_card.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Màn chi tiết đơn đặt sân ĐÃ HỦY (G11.F5/F6): không còn nút Gửi ảnh/Hủy; banner đỏ nằm ở đáy màn hình
/// (`bottomNavigationBar`), lý do hủy nằm ngay trên nội dung.
class PaymentCancelledView extends StatelessWidget {
  final Booking booking;
  final Invoice invoice;

  /// Khách vừa tự hủy đơn trên màn này.
  final bool cancelledByMe;

  /// Hiện khối "Chủ sân phải hoàn 100% = <[refundAmount]>" + nút nhập tài khoản nhận hoàn.
  final bool showRefundDue;
  final int refundAmount;
  final VoidCallback onBack;

  /// Mở form nhập tài khoản nhận hoàn với số tiền [refundAmount].
  final void Function(int refundAmount) onOpenRefundAccount;

  const PaymentCancelledView({
    super.key,
    required this.booking,
    required this.invoice,
    required this.cancelledByMe,
    required this.showRefundDue,
    required this.refundAmount,
    required this.onBack,
    required this.onOpenRefundAccount,
  });

  @override
  Widget build(BuildContext context) {
    final byOwner = invoice.nguoiHuy == 'owner';
    final byAdmin = invoice.nguoiHuy == 'admin';
    // G11.K9: lý do chủ sân từ chối lấy từ `lyDoTuChoiThanhToan` (ThanhToan.LyDoLoi), dự phòng bóc từ `lyDoHuy`.
    final reason = invoice.paymentRejectReason ?? Booking.rejectReasonFromCancel(invoice.lyDoHuy);
    final String title;
    final String message;
    if (cancelledByMe || invoice.nguoiHuy == 'customer') {
      title = 'Bạn đã hủy lịch đặt';
      message = 'Các khung giờ của đơn này đã được nhả lại cho người khác.';
    } else if (byOwner) {
      title = 'Chủ sân đã hủy lịch đặt';
      message = reason != null
          ? 'Chủ sân đã từ chối xác nhận thanh toán. Sân đã được nhả lại.'
          : 'Chủ sân đã hủy đơn này. Sân đã được nhả lại.';
    } else if (byAdmin) {
      title = 'Quản trị viên đã hủy lịch đặt';
      message = 'Quản trị viên đã từ chối thanh toán của đơn này. Bạn liên hệ quản trị viên nếu cần hỗ trợ thêm.';
    } else if (invoice.displayStatus == 'auto_cancelled_refund_declined') {
      title = 'Chủ sân từ chối hoàn tiền';
      message = 'Đơn đã tự động hủy vì chủ sân không duyệt kịp hạn, nhưng chủ sân từ chối hoàn tiền. '
          'Nếu không đồng ý, bạn có thể khiếu nại để quản trị viên xem xét.';
    } else if (invoice.displayStatus == 'auto_cancelled_overdue') {
      title = 'Đã hủy do quá hạn duyệt';
      message = 'Chủ sân không duyệt kịp hạn nên đơn đã được tự động hủy và chủ sân phải hoàn 100% cho bạn.';
    } else {
      title = 'Đã hủy do quá giờ thanh toán';
      message = 'Rất tiếc, sân không còn được giữ cho bạn. Bạn hãy đặt lại khung giờ khác nhé.';
    }
    final reasonLabel = byAdmin ? 'Lý do quản trị viên từ chối' : 'Lý do chủ sân từ chối';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
      children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(color: AppTheme.dangerSoft, shape: BoxShape.circle),
            child: const Icon(Icons.cancel_outlined, size: 30, color: AppTheme.danger),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13.5, color: paymentTextMuted, height: 1.35),
        ),
        if ((byOwner || byAdmin) && reason != null) ...[
          const SizedBox(height: 12),
          PaymentNoticeBox(
            icon: Icons.error_outline,
            color: AppTheme.danger,
            background: AppTheme.dangerSoft,
            child: Text('$reasonLabel: $reason', style: const TextStyle(fontSize: 13, height: 1.3)),
          ),
        ],
        if (showRefundDue) ...[
          const SizedBox(height: 12),
          _RefundDueBlock(
            invoice: invoice,
            amount: refundAmount,
            onOpenRefundAccount: () => onOpenRefundAccount(refundAmount),
          ),
        ],
        // G11.J14: khối "Chủ sân từ chối hoàn tiền" + lý do (nút khiếu nại nằm trên banner đáy).
        if (invoice.displayStatus == 'auto_cancelled_refund_declined') ...[
          const SizedBox(height: 12),
          PaymentNoticeBox(
            icon: Icons.report_problem_outlined,
            color: AppTheme.danger,
            background: AppTheme.dangerSoft,
            child: Text(
              'Chủ sân từ chối hoàn tiền'
              '${(invoice.amountToRefund ?? 0) > 0 ? ' ${formatMoney(invoice.amountToRefund!)}' : ''}.'
              '${(invoice.refundDeclineReason ?? '').isEmpty ? '' : '\nLý do: ${invoice.refundDeclineReason}'}'
              '${!invoice.canComplainRefund ? '\nBạn đã khiếu nại, quản trị viên đang xem xét.' : ''}',
              style: const TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600),
            ),
          ),
        ],
        PaymentOrderCard(booking: booking, invoice: invoice),
        const SizedBox(height: 16),
        Center(
          child: ElevatedButton(
            onPressed: onBack,
            style: ElevatedButton.styleFrom(
              backgroundColor: paymentGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              minimumSize: const Size(160, 44),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: const Text('Quay lại', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }
}

/// G11.J9: khối "Chủ sân phải hoàn 100% = <số tiền> trước <giờ>" + nút nhập tài khoản nhận hoàn.
class _RefundDueBlock extends StatelessWidget {
  final Invoice invoice;
  final int amount;
  final VoidCallback onOpenRefundAccount;

  const _RefundDueBlock({required this.invoice, required this.amount, required this.onOpenRefundAccount});

  @override
  Widget build(BuildContext context) {
    final deadline = invoice.refundDeadline;
    final when = deadline != null
        ? ' trước ${formatPaymentServerTime(deadline)}'
        : (invoice.refundWindowLabel != null ? ' trong ${invoice.refundWindowLabel}' : '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaymentNoticeBox(
          icon: Icons.currency_exchange,
          color: paymentOrange,
          background: paymentOrangeSoft,
          child: Text(
            'Chủ sân phải hoàn 100% = ${formatMoney(amount)}$when. '
            'Bạn nhập tài khoản nhận hoàn để chủ sân chuyển khoản cho đúng.',
            style: const TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onOpenRefundAccount,
          icon: const Icon(Icons.account_balance_outlined, size: 18),
          label: const Text('Nhập tài khoản nhận hoàn'),
        ),
      ],
    );
  }
}
