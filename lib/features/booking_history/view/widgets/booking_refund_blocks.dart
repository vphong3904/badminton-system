import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_history_style.dart';
import 'package:badminton_app/shared/model/booking_model.dart';
import 'package:badminton_app/shared/square_buttons.dart';

/// Chi tiết thanh toán (khớp bảng ThanhToan của backend) + khối hoàn tiền của đơn.
/// Chỉ hiện dòng nào backend thật sự có dữ liệu; không in "Chưa có mã" cho đơn không có giao dịch ngân hàng.
class PaymentProofBlock extends StatelessWidget {
  final Booking booking;

  /// Mở form nhập / sửa tài khoản nhận hoàn của đơn.
  final ValueChanged<Booking> onOpenRefundAccount;

  /// Xem ảnh chứng từ chủ sân đã chuyển hoàn (đường dẫn tương đối do backend trả).
  final ValueChanged<String> onShowProof;

  const PaymentProofBlock(
    this.booking, {
    required this.onOpenRefundAccount,
    required this.onShowProof,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    if (!booking.isPaid || booking.source != 'app') {
      return RefundInfoBlock(booking, onOpenRefundAccount: onOpenRefundAccount, onShowProof: onShowProof);
    }

    final rows = <Widget>[
      HistoryInfoRow('Phương thức', booking.paymentMethod),
      if (booking.transactionId != null)
        HistoryInfoRow('Mã giao dịch ngân hàng', booking.transactionId!),
      if (booking.paidAt != null)
        HistoryInfoRow('Thời gian thanh toán', formatHistoryDateTime(booking.paidAt!)),
      if (booking.transferContent != null)
        HistoryInfoRow('Nội dung chuyển khoản', booking.transferContent!),
    ];

    final hasBankData =
        booking.transactionId != null || booking.paidAt != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFDDF1E5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.verified, color: AppTheme.primaryColor, size: 19),
                  SizedBox(width: 6),
                  Text(
                    'Thông tin thanh toán',
                    style: TextStyle(
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...rows,
              if (!hasBankData)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Đơn đã được xác nhận thanh toán, chưa có chi tiết giao dịch ngân hàng.',
                    style: TextStyle(color: Colors.black54, fontSize: 11),
                  ),
                ),
            ],
          ),
        ),
        RefundInfoBlock(booking, onOpenRefundAccount: onOpenRefundAccount, onShowProof: onShowProof),
      ],
    );
  }
}

String _refundLabel(Booking booking) {
  switch (booking.refundDetail ?? booking.refundStatus) {
    case 'waiting_info':
    case 'processing':
      return 'Chờ chủ sân hoàn tiền';
    case 'refunded':
      return 'Chủ sân đã chuyển, chờ bạn xác nhận';
    case 'received':
      return 'Đã nhận lại tiền';
    case 'not_received':
      return 'Bạn báo chưa nhận, chờ chủ sân chuyển lại';
    case 'escalated':
      return 'Quá hạn hoàn, đã báo Admin hỗ trợ';
    case 'failed':
      return 'Hoàn tiền thất bại';
    case 'declined': // G11.J14
      return 'Chủ sân từ chối hoàn tiền';
    default:
      return 'Không hoàn tiền';
  }
}

/// Khối "Hoàn tiền": chỉ cho cancelled_refund_pending / cancelled_refunded / cancelled_refund_failed.
/// cancelled_no_refund hiện một dòng giải thích.
class RefundInfoBlock extends StatelessWidget {
  final Booking booking;
  final ValueChanged<Booking> onOpenRefundAccount;
  final ValueChanged<String> onShowProof;

  const RefundInfoBlock(
    this.booking, {
    required this.onOpenRefundAccount,
    required this.onShowProof,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    if (booking.isNoRefund) {
      return const Padding(
        padding: EdgeInsets.only(top: 10),
        child: Text(
          'Hủy dưới 12 giờ nên không được hoàn tiền',
          style: TextStyle(color: AppTheme.hintGrey, fontSize: 12.5),
        ),
      );
    }
    if (!booking.showRefundBlock) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.currency_exchange, color: Colors.orange, size: 19),
              SizedBox(width: 6),
              Text(
                'Hoàn tiền',
                style: TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // G11.J9: đơn tự hủy → nêu rõ chủ sân phải hoàn 100% bao nhiêu và trước giờ nào.
          if (booking.ownerMustRefund &&
              booking.refundDetail != 'received' &&
              booking.refundDetail != 'refunded' &&
              (booking.amountToRefund ?? booking.refundAmount) > 0) ...[
            Text(
              'Chủ sân phải hoàn 100% = ${formatMoney(booking.amountToRefund ?? booking.refundAmount)}'
              '${booking.refundDeadline != null ? ' trước ${formatHistoryDateTime(booking.refundDeadline!)}' : ''}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.35),
            ),
            const SizedBox(height: 8),
          ],
          HistoryInfoRow('Trạng thái', _refundLabel(booking)),
          HistoryInfoRow('Số tiền hoàn', formatMoney(booking.refundAmount)),
          // G11.J14: chủ sân từ chối hoàn → nêu rõ lý do (nằm ngay trên nút khiếu nại).
          if (booking.isRefundDeclined) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.dangerSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Chủ sân từ chối hoàn tiền'
                '${(booking.refundDeclineReason ?? '').isEmpty ? '' : '. Lý do: ${booking.refundDeclineReason}'}',
                style: const TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600, color: AppTheme.danger),
              ),
            ),
          ],
          if (booking.refundDeadline != null &&
              !booking.isRefundDeclined &&
              booking.refundDetail != 'received')
            HistoryInfoRow('Hạn chủ sân hoàn', formatHistoryDateTime(booking.refundDeadline!)),
          
          if (!booking.isRefundDeclined &&
              (booking.refundStatus == 'waiting_info' || booking.refundStatus == 'processing'))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                booking.refundDeadlineMinutes == null
                    ? '${booking.refundWindowText} Bạn theo dõi trạng thái tại đây.'
                    : 'Chủ sân phải hoàn tiền trong ${booking.refundWindowText} kể từ khi phát sinh khoản hoàn. Quá hạn mà chưa nhận được tiền, bạn có thể khiếu nại.',
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 11,
                ),
              ),
            ),

          if (booking.refundProofUrl != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
                onPressed: () => onShowProof(booking.refundProofUrl!),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('Xem ảnh chứng từ chủ sân đã chuyển'),
              ),
            ),
          if (booking.canEnterRefundAccount)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => onOpenRefundAccount(booking),
                icon: const Icon(Icons.account_balance_outlined, size: 18),
                label: const Text('Nhập / sửa TK nhận hoàn'),
              ),
            ),
          if (booking.complainedRefund)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                booking.isRefundDeclined
                    ? 'Bạn đã khiếu nại việc chủ sân từ chối hoàn tiền. Quản trị viên đang xem xét.'
                    : 'Bạn đã khiếu nại việc hoàn tiền. Chủ sân và quản trị viên đang xử lý.',
                style: const TextStyle(color: Colors.orange, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            )
          else if (booking.refundComplainFrom != null &&
              (booking.refundDetail == 'processing' ||
                  booking.refundDetail == 'not_received' ||
                  booking.refundDetail == 'escalated'))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Sau ${formatHistoryDateTime(booking.refundComplainFrom!)}, nếu chủ sân chưa hoàn, '
                'bạn có thể bấm "Khiếu nại" ở đơn này và chọn lý do "Chủ sân chậm hoàn tiền".',
                style: const TextStyle(color: Colors.black54, fontSize: 11),
              ),
            ),
          // G17.E: không còn nút "Đã nhận lại / Chưa nhận được" — chưa nhận được tiền thì bấm "Khiếu nại" (lý do "Chưa nhận được tiền hoàn").
          if (booking.refundDetail == 'refunded' && !booking.complainedRefund)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Chủ sân đã chuyển hoàn kèm ảnh chứng từ. Nếu chưa nhận được tiền, bấm "Khiếu nại" ở đơn này '
                'và chọn lý do "Chưa nhận được tiền hoàn".',
                style: TextStyle(fontSize: 12.5, height: 1.35, color: Colors.black54),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ảnh chứng từ chủ sân đã chuyển hoàn ([url] đã ghép địa chỉ backend).
void showRefundProofDialog(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => squareButtons(dialogContext, Dialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: InteractiveViewer(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Không tải được ảnh chứng từ.'),
                ),
              ),
            ),
          ),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Đóng')),
        ],
      ),
    )),
  );
}
