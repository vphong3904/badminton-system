import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';

/// Huy hiệu số tin chưa đọc (G18.E1): nền đỏ, chữ trắng đậm, hình viên thuốc.
/// Ẩn khi [count] <= 0; hiện `99+` khi [count] > 99.
class UnreadBadge extends StatelessWidget {
  final int count;

  const UnreadBadge(this.count, {super.key});

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppTheme.danger,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          height: 1.1,
        ),
      ),
    );
  }
}
