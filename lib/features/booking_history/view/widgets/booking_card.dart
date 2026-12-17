import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/shared/map_launcher.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_actions.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_history_style.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_notices.dart';
import 'package:badminton_app/features/booking_history/view/widgets/booking_refund_blocks.dart';
import 'package:badminton_app/shared/complaint_button.dart';
import 'package:badminton_app/shared/model/booking_model.dart';
import 'package:badminton_app/shared/round_icon_button.dart';

/// Thẻ một lịch đặt trong danh sách: thông tin chính, chip trạng thái, khối lý do/hoàn tiền và hàng nút hành động.
class BookingCard extends StatelessWidget {
  final Booking booking;
  final BookingActions actions;

  const BookingCard(this.booking, {required this.actions, super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFDDF1E5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFDDF1E5),
                  child: Icon(Icons.sports_tennis, color: Color(0xFF2FA672)),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        booking.court.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 4),

                      Text(
                        booking.court.address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                      if (booking.movedCourt && booking.movedFromCourt != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            'Chủ sân đã chuyển bạn từ ${booking.movedFromCourt} sang ${booking.courtName ?? booking.court.name}',
                            style: const TextStyle(fontSize: 12, color: Color(0xFFE67E00), fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),

                // Góc phải: mở Google Maps chỉ đường tới cơ sở.
                const SizedBox(width: 8),
                RoundIconButton(
                  tooltip: 'Chỉ đường',
                  icon: Icons.alt_route,
                  onTap: () => MapLauncher.openMap(
                    context,
                    mapLink: booking.court.mapLink,
                    address: booking.court.address,
                  ),
                ),
              ],
            ),

            const Divider(height: 22),

            HistoryInfoRow('Mã đặt sân', booking.id),
            if ((booking.courtName ?? '').trim().isNotEmpty) HistoryInfoRow('Sân đặt', booking.courtName!.trim()),
            HistoryInfoRow('Ngày chơi', formatHistoryDate(booking.date)),
            HistoryInfoRow('Giờ bắt đầu', booking.timeSlot),
            HistoryInfoRow('Giờ kết thúc', booking.endTimeSlot),
            HistoryInfoRow('Thời lượng', '${booking.durationMinutes} phút'),
            HistoryInfoRow('Tổng tiền', formatMoney(booking.totalPrice)),

            const SizedBox(height: 10),

            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                HistoryStatusChip(
                  booking.statusLabel,
                  historyStatusColor(booking.displayStatus),
                ),
                // Đơn chủ sân tạo (trả tại sân) không có trạng thái thanh toán trực tuyến nên giữ chip riêng.
                if (booking.source == 'owner')
                  HistoryStatusChip(
                    booking.paymentStatus,
                    historyPaymentColor(booking.paymentStatus),
                  ),
                if (booking.reviewed)
                  HistoryStatusChip(
                    'Đã đánh giá ★${booking.reviewStars ?? ''}',
                    AppTheme.primaryColor,
                  ),
                if (booking.complained)
                  HistoryStatusChip('Đã khiếu nại', Colors.orange),
              ],
            ),

            RejectReasonNotice(booking),
            CancelReasonNotice(booking),
            AwaitingApprovalNotice(booking, onCountdownZero: actions.onConfirmCountdownZero),
            NoShowNotice(booking, reviewNote: true),
            PaymentProofBlock(
              booking,
              onOpenRefundAccount: actions.openRefundAccount,
              onShowProof: actions.showRefundProof,
            ), // gồm cả khối hoàn tiền

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      actions.showDetail(booking);
                    },
                    child: const Text('Xem chi tiết'),
                  ),
                ),

                if (booking.canReview &&
                    booking.apiId != null &&
                    booking.court.venueId != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => actions.review(booking),
                      icon: const Icon(Icons.star_rounded, size: 18),
                      label: const Text('Đánh giá'),
                    ),
                  ),
                ],

                if (booking.canPay) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        actions.pay(booking);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2FA672),
                        foregroundColor: Colors.white,
                      ),
                      child: Text(booking.isPaymentRejected ? 'Gửi lại ảnh' : 'Thanh toán'),
                    ),
                  ),
                ],
                if (booking.canCancel) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        actions.cancel(booking);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.danger,
                      ),
                      child: const Text('Hủy đặt'),
                    ),
                  ),
                ],
              ],
            ),

            if (booking.canAcceptCourtMove || booking.canRejectCourtMove) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  if (booking.canAcceptCourtMove)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => actions.acceptCourtMove(booking),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Đồng ý chuyển sân'),
                      ),
                    ),
                  if (booking.canAcceptCourtMove && booking.canRejectCourtMove) const SizedBox(width: 8),
                  if (booking.canRejectCourtMove)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => actions.rejectCourtMove(booking),
                        icon: const Icon(Icons.swap_horiz, size: 18),
                        label: const Text('Từ chối chuyển sân'),
                        style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                      ),
                    ),
                ],
              ),
            ] else if (booking.movedCourt && booking.acceptedCourtMove) ...[
              const SizedBox(height: 8),
              const Row(
                children: [
                  Icon(Icons.check_circle, size: 16, color: AppTheme.primaryColor),
                  SizedBox(width: 6),
                  Text('Bạn đã đồng ý chuyển sân', style: TextStyle(fontSize: 12.5, color: AppTheme.primaryColor, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
            if (booking.canCheckIn) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => actions.scanCheckIn(booking),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: Text(booking.inCheckInWindow ? 'Quét QR check-in' : 'Quét QR check-in (khi đến sân)'),
                ),
              ),
            ] else if (booking.isCheckedIn && booking.checkedInAt != null) ...[
              const SizedBox(height: 8),
              CheckedInBadge(booking),
            ],

            // Cả app chỉ có MỘT nút "Khiếu nại" (lý do chọn trong form); khiếu nại rồi thì khóa nút.
            if (booking.canFileComplaint || booking.isComplaintSent) ...[
              const SizedBox(height: 8),
              ComplaintButton(
                label: booking.isComplaintSent ? 'Đã khiếu nại' : 'Khiếu nại',
                onPressed: booking.isComplaintSent ? null : () => actions.complain(booking),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
