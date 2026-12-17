import 'package:flutter/material.dart';

import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_common.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';

/// Danh sách ảnh đã gửi (mới nhất trước): kết quả + lý do nếu bị từ chối. Chỉ hiển thị dữ liệu backend.
class PaymentProofList extends StatelessWidget {
  final Invoice invoice;

  const PaymentProofList({super.key, required this.invoice});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ảnh đã gửi',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        for (final proof in invoice.proofs) _ProofTile(proof: proof),
      ],
    );
  }
}

class _ProofTile extends StatelessWidget {
  final PaymentProof proof;

  const _ProofTile({required this.proof});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (proof.result) {
      'accepted' => ('Đã chấp nhận', paymentGreen),
      'rejected' => ('Bị từ chối', paymentRed),
      _ => ('Đang chờ chủ sân', paymentOrange),
    };
    final url = proof.resolvedImageUrl;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE5E7EB)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => showPaymentImageDialog(
              context,
              InteractiveViewer(child: Image.network(url, fit: BoxFit.contain)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                url,
                width: 64,
                height: 64,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => const SizedBox(
                  width: 64,
                  height: 64,
                  child: Icon(Icons.broken_image_outlined, color: Colors.black38),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  'Gửi lúc ${formatPaymentServerTime(proof.sentAt)}',
                  style: const TextStyle(fontSize: 12, color: paymentTextMuted),
                ),
                if (proof.transferredAt != null)
                  Text(
                    'Giờ chuyển: ${formatPaymentServerTime(proof.transferredAt!)}',
                    style: const TextStyle(fontSize: 12, color: paymentTextMuted),
                  ),
                if (proof.isRejected && proof.reason != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Lý do: ${proof.reason}',
                    style: const TextStyle(fontSize: 12.5, height: 1.3, color: paymentRed),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
