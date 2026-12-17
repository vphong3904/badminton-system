import 'package:flutter/material.dart';

/// Kích thước và màu của bảng lịch đặt sân (dùng chung giữa màn lịch và các widget con).
class BookingStyle {
  const BookingStyle._();

  static const double cellWidth = 64;
  static const double rowHeight = 56;
  static const double headerHeight = 44;
  static const double nameWidth = 92;

  /// Nhãn giờ nằm đúng trên đường kẻ giữa 2 cột nên cần chừa mỗi bên nửa nhãn.
  static const double labelWidth = 48;
  static const double gutter = labelWidth / 2;

  static const Color bookedColor = Color(0xFFE5484D);
  static const Color lockedColor = Color(0xFFBDBDBD);
  static const Color pastColor = Color(0xFFEFEFEF);
  static const Color lineColor = Color(0xFFE3E6EA);
}
