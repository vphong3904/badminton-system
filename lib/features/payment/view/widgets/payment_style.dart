import 'package:flutter/material.dart';

/// Màu chủ đạo của màn thanh toán.
const Color paymentGreen = Color(0xFF2FA672);
const Color paymentGreenLight = Color(0xFFDDF1E5);

/// Màu cam của khối "chờ chủ sân xác nhận" / cảnh báo hạn duyệt.
const Color paymentOrange = Color(0xFFE67E00);
const Color paymentOrangeSoft = Color(0xFFFFF3E0);

/// Màu đỏ của khối lỗi / từ chối.
const Color paymentRed = Color(0xFFD64545);
const Color paymentRedSoft = Color(0xFFFDECEC);

const Color paymentTextMuted = Color(0xFF6B7280);
const Color paymentTextStrong = Color(0xFF1F2937);

/// Nút khiếu nại dùng trong màn thanh toán (do `PaymentScreen` dựng từ `ComplaintButton`).
typedef PaymentComplaintButtonBuilder = Widget Function({double? height});
