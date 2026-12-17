import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';

/// Hiện hộp thoại ở GIỮA màn hình, đè lên trang đang mở (nền mờ phía sau).
/// Chạm ra ngoài, bấm nút X hoặc nút Back của máy đều đóng và trả về null.
Future<T?> showCenterDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Đóng',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        builder(dialogContext),
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Khung chung cho mọi hộp thoại giữa màn hình: tiêu đề + nút X ở góc phải.
/// Phần [child] do từng hộp tự dựng (lịch, bánh xe giờ, danh sách chọn...).
class CenterDialogShell extends StatelessWidget {
  final String title;
  final Widget child;
  final double maxWidth;

  const CenterDialogShell({
    super.key,
    required this.title,
    required this.child,
    this.maxWidth = 360,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  const SizedBox(width: 48),
                  Expanded(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 22, color: AppTheme.ink),
                  ),
                ],
              ),
            ),
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}

/// Cặp nút "Huỷ" / "Xác nhận" dùng ở đáy các hộp thoại giữa màn hình.
class CenterDialogActions extends StatelessWidget {
  final String confirmLabel;
  final VoidCallback onConfirm;
  final String cancelLabel;

  const CenterDialogActions({
    super.key,
    required this.onConfirm,
    this.confirmLabel = 'Xác nhận',
    this.cancelLabel = 'Huỷ',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 42,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.mintSoft,
                foregroundColor: AppTheme.primaryColor,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                cancelLabel,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 42,
            child: FilledButton(
              onPressed: onConfirm,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                confirmLabel,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Hộp chọn 1 trong nhiều giá trị (tỉnh, quận, khung giờ...).
/// Trả về '' nếu chọn dòng "tất cả" ([allLabel] != null), null nếu đóng mà không chọn.
Future<String?> showOptionDialog(
  BuildContext context, {
  required String title,
  required List<String> options,
  String? selected,
  String? allLabel,
}) {
  return showCenterDialog<String>(
    context,
    builder: (dialogContext) {
      final maxHeight = MediaQuery.sizeOf(dialogContext).height * 0.55;
      Widget tile(String label, String result, bool checked) => ListTile(
        dense: true,
        title: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: checked ? FontWeight.w700 : FontWeight.w400,
            color: checked ? AppTheme.primaryColor : AppTheme.ink,
          ),
        ),
        trailing: checked
            ? const Icon(Icons.check, size: 20, color: AppTheme.primaryColor)
            : null,
        onTap: () => Navigator.pop(dialogContext, result),
      );

      return CenterDialogShell(
        title: title,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              if (allLabel != null) tile(allLabel, '', selected == null),
              for (final option in options) tile(option, option, option == selected),
            ],
          ),
        ),
      );
    },
  );
}
