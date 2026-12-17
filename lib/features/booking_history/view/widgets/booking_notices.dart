import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/confirm_deadline.dart';
import 'package:badminton_app/shared/confirm_countdown_text.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// "Bạn đã đánh giá N sao".
class ReviewedBadge extends StatelessWidget {
  final Booking booking;

  const ReviewedBadge(this.booking, {super.key});

  @override
  Widget build(BuildContext context) {
    final stars = booking.reviewStars;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.star_rounded, color: AppTheme.star, size: 20),
        const SizedBox(width: 4),
        Text(
          stars == null ? 'Bạn đã đánh giá sân này' : 'Bạn đã đánh giá $stars sao',
          style: const TextStyle(color: AppTheme.hintGrey),
        ),
      ],
    );
  }
}

/// "Đã check-in lúc HH:mm" (chỉ dùng khi `checkedInAt` có giá trị).
class CheckedInBadge extends StatelessWidget {
  final Booking booking;

  const CheckedInBadge(this.booking, {super.key});

  @override
  Widget build(BuildContext context) {
    final at = booking.checkedInAt!;
    String two(int v) => v.toString().padLeft(2, '0');
    return Row(
      children: [
        const Icon(Icons.verified_rounded, size: 18, color: AppTheme.primaryColor),
        const SizedBox(width: 6),
        Text(
          'Đã check-in lúc ${two(at.hour)}:${two(at.minute)}',
          style: const TextStyle(color: AppTheme.primaryColor, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// Lý do chủ sân từ chối ảnh chuyển khoản (`payment_rejected`) — nút "Gửi lại ảnh" nằm ở hàng nút.
class RejectReasonNotice extends StatelessWidget {
  final Booking booking;

  const RejectReasonNotice(this.booking, {super.key});

  @override
  Widget build(BuildContext context) {
    final reason = booking.rejectReason;
    if (!booking.isPaymentRejected || reason == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        'Chủ sân từ chối ảnh chuyển khoản: $reason',
        style: const TextStyle(color: AppTheme.danger, fontSize: 12.5, height: 1.35),
      ),
    );
  }
}

/// Lý do hủy hiển thị ở thẻ đơn (G11.G6): chủ sân / Admin từ chối thanh toán → "Lý do từ chối: …".
/// Giữ riêng `payment_rejected` (đơn cũ) ở [RejectReasonNotice].
class CancelReasonNotice extends StatelessWidget {
  final Booking booking;

  const CancelReasonNotice(this.booking, {super.key});

  @override
  Widget build(BuildContext context) {
    if (booking.displayStatus != 'cancelled_owner_rejected' && booking.displayStatus != 'cancelled_admin_rejected') {
      return const SizedBox.shrink();
    }
    final reason = booking.paymentRejectReason ?? Booking.rejectReasonFromCancel(booking.lyDoHuy);
    final who = booking.displayStatus == 'cancelled_admin_rejected' ? 'Quản trị viên' : 'Chủ sân';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        reason == null ? '$who đã từ chối thanh toán của bạn.' : '$who từ chối thanh toán: $reason',
        style: const TextStyle(color: AppTheme.danger, fontSize: 12.5, height: 1.35),
      ),
    );
  }
}

/// G17 (YC-7): đơn hoàn thành nhưng khách không check-in. [reviewNote] = thêm dòng "không thể đánh giá"
/// (thẻ đơn; ở sheet chi tiết dòng này nằm đúng chỗ nút "Đánh giá sân").
class NoShowNotice extends StatelessWidget {
  final Booking booking;
  final bool reviewNote;

  const NoShowNotice(this.booking, {this.reviewNote = false, super.key});

  @override
  Widget build(BuildContext context) {
    if (!booking.noShow || !booking.isCompleted) return const SizedBox.shrink();
    final note = (booking.noShowNote ?? '').trim();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E8),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.person_off_outlined, size: 18, color: Color(0xFFB26A00)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  note.isEmpty ? 'Khách không đến sân (không check-in)' : note,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFFB26A00), fontWeight: FontWeight.w600),
                ),
                if (reviewNote) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Đơn không check-in nên không thể đánh giá.',
                    style: TextStyle(fontSize: 12, color: AppTheme.hintGrey),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Đơn đã gửi ảnh, chờ chủ sân duyệt (`awaiting_owner_approval`, G9.M1): sân ĐÃ được giữ cho khách.
/// G11.J8.7: thẻ đếm về 0 → [onCountdownZero] (tải lại ngầm danh sách từ máy chủ; app KHÔNG tự đổi trạng thái đơn).
/// G11.J8.6: câu mô tả hạn duyệt theo `mucHanDuyet`/`soPhutXacNhan` (2 giờ | 30 phút | 15 phút).
class AwaitingApprovalNotice extends StatelessWidget {
  final Booking booking;
  final VoidCallback onCountdownZero;

  const AwaitingApprovalNotice(this.booking, {required this.onCountdownZero, super.key});

  @override
  Widget build(BuildContext context) {
    if (booking.displayStatus != 'awaiting_owner_approval') return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 18, color: Color(0xFFE67E00)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // G11.J8.7: đếm ngược gọn theo giờ máy chủ; một bộ đếm dùng chung cho mọi thẻ.
                if (booking.hanXacNhanEpochMs != null) ...[
                  ConfirmCountdownText(
                    deadlineEpochMs: booking.hanXacNhanEpochMs,
                    onZero: onCountdownZero,
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  'Sân đã được giữ cho bạn, đang chờ chủ sân xác nhận khoản chuyển. '
                  '${ConfirmDeadline.notice(mucHanDuyet: booking.mucHanDuyet, soPhutXacNhan: booking.confirmMinutes)}',
                  style: const TextStyle(fontSize: 12.5, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
