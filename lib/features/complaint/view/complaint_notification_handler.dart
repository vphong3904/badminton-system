import 'package:flutter/material.dart';

import 'package:badminton_app/core/router/app_navigation.dart';
import 'package:badminton_app/core/router/notification_router.dart';
import 'package:badminton_app/features/complaint/view/screens/my_complaints_screen.dart';
import 'package:badminton_app/features/complaint/viewmodel/complaint_viewmodel.dart';

/// Chạm thông báo khiếu nại gửi cho khách (kết quả / chủ sân giải trình) → mở "Khiếu nại của tôi".
/// Đăng ký vào `NotificationRouter` ở `main.dart`.
Future<bool> handleComplaintNotification(BuildContext context, NotificationRoute route) async {
  final isComplaint = (route.type == 'complaint_resolved' || route.type == 'complaint_received') && route.refType == 'complaint';
  if (!isComplaint) return false;
  // G11.K10: Admin CHẤP NHẬN khiếu nại bị từ chối thanh toán → mở thẳng đơn (khối "chủ sân phải hoàn 100%" + nhập TK
  // nhận hoàn). Bị bác / loại khác / không tìm thấy đơn → mở "Khiếu nại của tôi" (có lý do của Admin).
  if (route.type == 'complaint_resolved' && route.refId != null) {
    final vm = ComplaintViewModel();
    final int? bookingId;
    try {
      bookingId = await vm.findUpheldRejectedPaymentBookingId(route.refId!);
    } finally {
      vm.dispose();
    }
    if (!context.mounted) return true;
    if (bookingId != null) {
      AppNavigation.setPendingBookingId(bookingId);
      Navigator.pop(context);
      AppNavigation.requestOpenBookingHistory();
      return true;
    }
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyComplaintsScreen()));
  return true;
}
