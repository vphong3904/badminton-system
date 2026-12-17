import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';

/// Thanh đáy của đơn còn mở: tổng tiền + "Gửi ảnh xác nhận"/"Kiểm tra lại" + "Hủy lịch đặt".
///
/// Đơn còn mở KHÔNG có nút khiếu nại: khiếu nại chậm duyệt chỉ có sau khi đơn "Đã tự động hủy".
class PaymentBottomBar extends StatelessWidget {
  final Invoice invoice;
  final bool checking;
  final bool cancelling;
  final bool hasPickedImage;
  final VoidCallback onCheck;

  /// Chưa gửi ảnh: hủy thật (gọi API). Đã gửi ảnh chờ chủ sân duyệt: [onCannotCancel] (hộp hướng dẫn, KHÔNG gọi API).
  final VoidCallback onCancel;
  final VoidCallback onCannotCancel;

  const PaymentBottomBar({
    super.key,
    required this.invoice,
    required this.checking,
    required this.cancelling,
    required this.hasPickedImage,
    required this.onCheck,
    required this.onCancel,
    required this.onCannotCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, -2)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Thanh toán:', style: TextStyle(color: Colors.black54, fontSize: 13)),
                Text('Tiền sân', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Tổng :', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(
                  formatMoney(invoice.amount),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: paymentGreen),
                ),
              ],
            ),
            // Đặt sân đã gửi ảnh, chờ chủ sân duyệt (chưa chọn ảnh mới): bỏ nút "Kiểm tra lại", chỉ còn nút Hủy.
            if (!invoice.isAwaitingOwner || hasPickedImage) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        onPressed: checking ? null : onCheck,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: paymentGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          disabledBackgroundColor: paymentGreen.withValues(alpha: 0.6),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: checking
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                              )
                            : Text(
                                invoice.isAwaitingOwner && !hasPickedImage ? 'Kiểm tra lại' : 'Gửi ảnh xác nhận',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            // Đặt sân: luôn hiện nút Hủy. Nút rộng bằng nút Khiếu nại, bo góc 12, màu đỏ (nền đỏ nhạt + viền đỏ).
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                onPressed: cancelling || checking ? null : (invoice.isAwaitingOwner ? onCannotCancel : onCancel),
                icon: cancelling
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.danger),
                      )
                    : const Icon(Icons.close_rounded, size: 18),
                label: const Text(
                  'Hủy lịch đặt',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.danger,
                  disabledForegroundColor: AppTheme.danger.withValues(alpha: 0.5),
                  backgroundColor: AppTheme.dangerSoft,
                  side: BorderSide(color: AppTheme.danger.withValues(alpha: 0.55)),
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
