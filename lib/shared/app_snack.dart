import 'package:flutter/material.dart';

/// Thời gian hiển thị chung của mọi banner/thông báo nhanh trong app (SnackBar, banner mất kết nối).
const Duration kBannerDuration = Duration(seconds: 2);

extension SingleSnackBar on ScaffoldMessengerState {
  /// Giống `showSnackBar` nhưng **xóa cả hàng đợi** trước khi hiện: khách bấm liên tục một nút
  /// thì chỉ còn đúng 1 thông báo (cái mới nhất), không xếp hàng nối đuôi nhau.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSingleSnackBar(SnackBar bar) {
    clearSnackBars();
    return showSnackBar(bar);
  }
}
