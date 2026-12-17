import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_common.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';

/// Mã QR tự vẽ từ nội dung VietQR (nền trắng + viền trắng để app ngân hàng quét dễ).
class PaymentLocalQr extends StatelessWidget {
  final String payload;
  final double size;

  const PaymentLocalQr({super.key, required this.payload, required this.size});

  @override
  Widget build(BuildContext context) {
    return QrImageView(
      data: payload,
      size: size,
      padding: EdgeInsets.zero,
      backgroundColor: Colors.white,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      errorStateBuilder: (context, error) => const Center(
        child: Text(
          'Không tạo được mã QR',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12),
        ),
      ),
    );
  }
}

/// Xem mã QR toàn màn hình (tự vẽ từ [payload]; không có thì tải ảnh dự phòng [url]).
void showPaymentQrFullScreen(BuildContext context, {String? payload, String? url}) {
  if (payload == null && url == null) return;
  showPaymentImageDialog(
    context,
    payload != null
        ? AspectRatio(aspectRatio: 1, child: PaymentLocalQr(payload: payload, size: 300))
        : InteractiveViewer(child: Image.network(url!, fit: BoxFit.contain)),
    padding: 16,
  );
}

/// Thẻ chuyển khoản: mã QR (bấm để phóng to), tên/số tài khoản/ngân hàng/số tiền/nội dung CK và nút "Tải QR".
class PaymentQrCard extends StatelessWidget {
  final Invoice invoice;
  final bool saving;
  final VoidCallback onDownload;

  const PaymentQrCard({
    super.key,
    required this.invoice,
    required this.saving,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final qrUrl = invoice.qrUrl;
    final qrPayload = invoice.qrPayload;
    final hasQr = qrPayload != null || qrUrl != null;
    final account = invoice.accountNumber;
    final name = invoice.accountName;
    final bank = invoice.bankName ?? invoice.bankCode;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFD9DDE1)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: !hasQr ? null : () => showPaymentQrFullScreen(context, payload: qrPayload, url: qrUrl),
            child: SizedBox(
              width: 112,
              height: 112,
              child: !hasQr
                  ? const Icon(Icons.qr_code_2, size: 80, color: Colors.black26)
                  // Ưu tiên tự vẽ QR từ nội dung backend gửi (offline); chỉ khi không có
                  // mới tải ảnh dự phòng từ mạng.
                  : qrPayload != null
                  ? PaymentLocalQr(payload: qrPayload, size: 112)
                  : Image.network(
                      qrUrl!,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, progress) => progress == null
                          ? child
                          : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      errorBuilder: (context, error, stack) => const Center(
                        child: Text(
                          'Không tải được mã QR',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (name != null)
                  Text(
                    name,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                if (account != null) PaymentInfoLine(label: 'Số tài khoản', value: account),
                if (bank != null) PaymentInfoLine(label: 'Ngân hàng', value: bank),
                PaymentInfoLine(label: 'Số tiền', value: formatMoney(invoice.amount)),
                PaymentInfoLine(label: 'Nội dung CK', value: invoice.transferContent, strong: true),
                if (hasQr)
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: saving ? null : onDownload,
                      icon: saving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download, size: 16),
                      label: const Text('Tải QR', style: TextStyle(fontSize: 13)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: paymentGreen,
                        side: const BorderSide(color: paymentGreen),
                        visualDensity: VisualDensity.compact,
                        minimumSize: const Size(0, 34),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
