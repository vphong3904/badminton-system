import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';

/// Banner trạng thái màu đỏ (G11.F3): nền đỏ, chữ trắng đậm, icon `cancel_outlined`, **bo góc 12** giống
/// nút Khiếu nại ([ComplaintButton]) nhưng **không bấm được**.
///
/// Mặc định ([bottomBar] = true) dùng làm `bottomNavigationBar` của màn chi tiết đơn đã hủy
/// ("Bạn đã hủy lịch đặt", "Chủ sân đã hủy lịch đặt", "Quản trị viên đã hủy lịch đặt"...): thanh trắng ở đáy,
/// banner đỏ bo góc nằm trong, nút hành động (nếu có, vd Khiếu nại) đặt ngay phía trên banner qua [above].
/// Đặt [bottomBar] = false khi nhúng trong nội dung khác (vd bottom sheet chi tiết đơn): chỉ trả về khối đỏ bo góc.
class StatusBanner extends StatelessWidget {
  /// Nội dung hiển thị.
  final String message;

  /// Widget đặt ngay trên banner (vd nút "Khiếu nại"); null = không có.
  final Widget? above;

  /// true: thanh đáy màn hình (nền trắng + SafeArea); false: chỉ khối banner đỏ bo góc.
  final bool bottomBar;

  const StatusBanner({
    super.key,
    required this.message,
    this.above,
    this.bottomBar = true,
  });

  @override
  Widget build(BuildContext context) {
    final banner = IgnorePointer( // banner không bấm được
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppTheme.danger,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cancel_outlined, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!bottomBar) return banner;

    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: const Color(0x33000000),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (above != null) ...[
                above!,
                const SizedBox(height: 10),
              ],
              banner,
            ],
          ),
        ),
      ),
    );
  }
}
