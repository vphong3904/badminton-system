import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';

/// Nút "Khiếu nại" dùng chung (thanh toán, lịch đặt, đơn đã hủy...) — cả app chỉ có MỘT kiểu nút khiếu nại, không kèm chữ
/// phụ trong ngoặc. Đã khiếu nại rồi thì chuyển sang trạng thái "Đã khiếu nại" và không bấm được.
class ComplaintButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool compact;
  final double? height; // đặt để thu nhỏ nút (mặc định cao 44)
  final String label;

  const ComplaintButton({
    super.key,
    required this.onPressed,
    this.compact = false,
    this.height,
    this.label = 'Khiếu nại',
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color = enabled ? AppTheme.warning : AppTheme.hintGrey;
    return SizedBox(
      width: compact ? null : double.infinity,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(
          enabled ? Icons.report_problem_outlined : Icons.check_circle_outline,
          size: 18,
        ),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          disabledForegroundColor: AppTheme.hintGrey,
          backgroundColor: enabled ? AppTheme.warningSoft : Colors.transparent,
          side: BorderSide(
            color: enabled ? AppTheme.warning.withValues(alpha: 0.55) : AppTheme.fieldBorder,
          ),
          minimumSize: Size(0, height ?? 44),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}
