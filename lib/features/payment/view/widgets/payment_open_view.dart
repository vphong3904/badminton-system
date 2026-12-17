import 'package:flutter/material.dart';

import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_common.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_countdown_header.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_order_card.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_proof_list.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_qr_card.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_upload_box.dart';
import 'package:badminton_app/features/payment/viewmodel/payment_viewmodel.dart';

/// Nội dung đơn còn mở: đếm ngược, thẻ đơn, phương thức thanh toán (QR, ảnh đã gửi, lý do từ chối, ô tải ảnh).
class PaymentOpenView extends StatelessWidget {
  final PaymentViewModel vm;
  final Invoice invoice;
  final VoidCallback onPickImage;
  final VoidCallback onDownloadQr;

  const PaymentOpenView({
    super.key,
    required this.vm,
    required this.invoice,
    required this.onPickImage,
    required this.onDownloadQr,
  });

  @override
  Widget build(BuildContext context) {
    final amountText = formatMoney(invoice.amount);
    final awaiting = invoice.isAwaitingOwner;
    final showUploader = !awaiting; // chỉ gửi 1 ảnh: đã gửi rồi thì không còn ô tải ảnh
    final notice = vm.confirmNoticeFor(invoice);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        PaymentCountdownHeader(
          awaiting: awaiting,
          confirmRemaining: vm.confirmRemaining,
          holdCountdownText: vm.holdCountdownText,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PaymentOrderCard(booking: vm.booking, invoice: invoice),
              const SizedBox(height: 16),
              const Text(
                'Phương thức thanh toán',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: paymentGreen),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (invoice.paymentNotConfigured) ...[
                      const PaymentNoticeBox(
                        icon: Icons.info_outline,
                        color: paymentRed,
                        background: paymentRedSoft,
                        child: Text(
                          'Hiện chưa có mã QR để chuyển khoản. Sân vẫn được giữ cho bạn, '
                          'bạn hãy quay lại sau ít phút hoặc nhờ quản trị viên hỗ trợ nhé.',
                          style: TextStyle(fontSize: 13, height: 1.3),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    PaymentQrCard(invoice: invoice, saving: vm.savingQr, onDownload: onDownloadQr),
                    const SizedBox(height: 14),
                    if (invoice.proofs.isNotEmpty) ...[
                      PaymentProofList(invoice: invoice),
                      const SizedBox(height: 12),
                    ],
                    if (invoice.rejectReason != null && !awaiting) ...[
                      PaymentNoticeBox(
                        icon: Icons.error_outline,
                        color: paymentRed,
                        background: paymentRedSoft,
                        child: Text(
                          'Chủ sân chưa xác nhận khoản chuyển của bạn. Lý do: ${invoice.rejectReason}. '
                          'Bạn kiểm tra lại và gửi ảnh chuyển khoản mới nhé.',
                          style: const TextStyle(fontSize: 13, height: 1.3),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (awaiting)
                      PaymentNoticeBox(
                        icon: Icons.hourglass_top_rounded,
                        color: paymentOrange,
                        background: paymentOrangeSoft,
                        child: Text(
                          'Chủ sân đã nhận được ảnh chuyển khoản của bạn. '
                          'Đơn sẽ hoàn tất ngay khi chủ sân xác nhận đã nhận tiền. '
                          '$notice',
                          style: const TextStyle(fontSize: 13, height: 1.3),
                        ),
                      )
                    else
                      PaymentNoticeBox(
                        icon: Icons.warning_amber_rounded,
                        color: const Color(0xFFF59E0B),
                        background: paymentOrangeSoft,
                        child: Text.rich(
                          TextSpan(
                            style: const TextStyle(fontSize: 13, height: 1.3),
                            children: [
                              const TextSpan(text: 'Vui lòng chuyển khoản '),
                              TextSpan(
                                text: amountText,
                                style: const TextStyle(color: paymentGreen, fontWeight: FontWeight.w700),
                              ),
                              const TextSpan(text: ' và gửi ảnh vào ô bên dưới để hoàn tất đặt lịch!'),
                            ],
                          ),
                        ),
                      ),
                    if (!awaiting) ...[
                      const SizedBox(height: 12),
                      PaymentNoticeBox(
                        icon: vm.isUrgent ? Icons.bolt_rounded : Icons.hourglass_top_rounded,
                        color: paymentOrange,
                        background: paymentOrangeSoft,
                        child: Text(
                          '${vm.isUrgent ? 'Đơn đặt gấp (sắp đến giờ chơi). ' : ''}$notice',
                          style: const TextStyle(fontSize: 13, height: 1.3),
                        ),
                      ),
                    ],
                    if (showUploader) ...[
                      const SizedBox(height: 16),
                      Text.rich(
                        TextSpan(
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          children: [
                            const TextSpan(text: 'Hình ảnh thanh toán '),
                            TextSpan(text: '*', style: TextStyle(color: Colors.red.shade600)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      PaymentUploadBox(
                        bytes: vm.pickedBytes,
                        missingImage: vm.missingImage,
                        busy: vm.checking,
                        onPick: onPickImage,
                        onClear: vm.clearImage,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
