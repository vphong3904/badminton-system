import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:badminton_app/core/theme/app_theme.dart';

/// G17.G13 (YC-9): AppBar xanh dùng chung cho các màn đặt sân → xác nhận → thanh toán.
/// Nền [AppTheme.primaryColor], chữ + biểu tượng trắng (nút quay lại luôn thấy rõ, cả khi đang tải/lỗi,
/// cả khi máy bật chế độ tối), không đổ bóng, thanh trạng thái trong suốt với biểu tượng sáng.
AppBar appBarXanh({
  required Widget title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  bool centerTitle = true,
  double titleFontSize = 17,
}) {
  return AppBar(
    title: title,
    centerTitle: centerTitle,
    automaticallyImplyLeading: true,
    backgroundColor: AppTheme.primaryColor,
    foregroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
    iconTheme: const IconThemeData(color: Colors.white),
    actionsIconTheme: const IconThemeData(color: Colors.white),
    titleTextStyle: TextStyle(
      color: Colors.white,
      fontSize: titleFontSize,
      fontWeight: FontWeight.w700,
    ),
    actions: actions,
    bottom: bottom,
  );
}
