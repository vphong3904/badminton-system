import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:badminton_app/features/payment/view/widgets/payment_style.dart';

/// Ô chọn ảnh viền nét đứt; sau khi chọn thì xem trước + đổi/xoá.
class PaymentUploadBox extends StatelessWidget {
  final Uint8List? bytes;

  /// Bấm gửi mà chưa chọn ảnh → viền đỏ.
  final bool missingImage;

  /// Đang gửi ảnh: khóa mọi thao tác.
  final bool busy;
  final VoidCallback onPick;
  final VoidCallback onClear;

  const PaymentUploadBox({
    super.key,
    required this.bytes,
    required this.missingImage,
    required this.busy,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final preview = bytes;
    final borderColor = missingImage ? Colors.red.shade400 : paymentGreen;

    return GestureDetector(
      onTap: busy ? null : onPick,
      child: CustomPaint(
        painter: _DashedBorderPainter(color: borderColor, radius: 16),
        child: Container(
          width: double.infinity,
          height: 150,
          alignment: Alignment.center,
          child: preview == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_photo_alternate_outlined, size: 40, color: borderColor),
                    const SizedBox(height: 6),
                    Text(
                      'Tải ảnh chuyển khoản',
                      style: TextStyle(
                        color: borderColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'PNG, JPG (tối đa 5MB)',
                      style: TextStyle(fontSize: 12, color: paymentTextMuted),
                    ),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(preview, fit: BoxFit.contain),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Row(
                        children: [
                          _RoundAction(icon: Icons.edit_outlined, enabled: !busy, onTap: onPick),
                          const SizedBox(width: 6),
                          _RoundAction(icon: Icons.close, enabled: !busy, onTap: onClear),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _RoundAction({required this.icon, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 30,
        height: 30,
        decoration: const BoxDecoration(color: Color(0xCC000000), shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 16),
      ),
    );
  }
}

/// Viền nét đứt bo góc cho ô tải ảnh (không cần thêm package).
class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 9), paint);
        distance += 15;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color || old.radius != radius;
}
