import 'package:flutter/material.dart';

/// Nút hình chữ nhật bo góc 12 (không dùng dạng viên thuốc mặc định của Material 3), cùng kiểu nút Khiếu nại /
/// Hủy ở màn Thanh toán. Dùng cho khu vực Lịch đặt: danh sách, chi tiết, thanh toán, hủy, hoàn tiền, khiếu nại, đánh giá.
/// Nút nào tự đặt `shape` trong `styleFrom` thì giữ shape riêng.
final OutlinedBorder kSquareButtonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

ThemeData squareButtonTheme(ThemeData base) => base.copyWith(
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: (base.elevatedButtonTheme.style ?? const ButtonStyle()).copyWith(shape: WidgetStatePropertyAll(kSquareButtonShape)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: (base.filledButtonTheme.style ?? const ButtonStyle()).copyWith(shape: WidgetStatePropertyAll(kSquareButtonShape)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: (base.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(shape: WidgetStatePropertyAll(kSquareButtonShape)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: (base.textButtonTheme.style ?? const ButtonStyle()).copyWith(shape: WidgetStatePropertyAll(kSquareButtonShape)),
      ),
    );

/// Bọc [child] (màn, bảng, hộp thoại) bằng theme nút vuông bo góc.
Widget squareButtons(BuildContext context, Widget child) =>
    Theme(data: squareButtonTheme(Theme.of(context)), child: child);
