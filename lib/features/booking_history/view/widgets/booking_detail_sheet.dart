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
import 'package:badminton_app/shared/square_buttons.dart';
import 'package:badminton_app/shared/status_banner.dart';

/// Bảng chi tiết lịch đặt (bottom sheet). Các nút hành động đóng bảng rồi gọi [actions].
void showBookingDetailSheet(BuildContext context, Booking booking, BookingActions actions) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return squareButtons(context, SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Chi tiết lịch đặt',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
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

                  const SizedBox(height: 16),

                  // G17.G11 (YC-8): "Đã check-in lúc HH:mm" nằm ĐẦU sheet, trên mã đơn/sân/ngày giờ.
                  if (booking.isCheckedIn && booking.checkedInAt != null) ...[
                    CheckedInBadge(booking),
                    const SizedBox(height: 12),
                  ],

                  HistoryInfoRow('Mã đặt sân', booking.id),
                  HistoryInfoRow('Cơ sở', booking.court.name),
                  if ((booking.courtName ?? '').trim().isNotEmpty) HistoryInfoRow('Sân đặt', booking.courtName!.trim()),
                  HistoryInfoRow('Địa chỉ', booking.court.address),
                  HistoryInfoRow('Ngày chơi', formatHistoryDate(booking.date)),
                  HistoryInfoRow('Giờ bắt đầu', booking.timeSlot),
                  HistoryInfoRow('Giờ kết thúc', booking.endTimeSlot),
                  HistoryInfoRow('Thời lượng', '${booking.durationMinutes} phút'),
                  HistoryInfoRow('Tổng tiền', formatMoney(booking.totalPrice)),
                  HistoryInfoRow('Trạng thái đặt sân', booking.statusLabel),
                  HistoryInfoRow('Trạng thái thanh toán', booking.paymentStatus),

                  RejectReasonNotice(booking),
                  NoShowNotice(booking),
                  PaymentProofBlock(
              booking,
              onOpenRefundAccount: actions.openRefundAccount,
              onShowProof: actions.showRefundProof,
            ), // gồm cả khối hoàn tiền

                  const SizedBox(height: 16),

                  if (booking.canCheckIn) ...[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          actions.scanCheckIn(booking);
                        },
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: const Text('Quét QR check-in'),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],

                  if (booking.canReview &&
                      booking.apiId != null &&
                      booking.court.venueId != null)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          actions.review(booking);
                        },
                        icon: const Icon(Icons.star_rounded),
                        label: const Text('Đánh giá sân'),
                      ),
                    )
                  else if (booking.reviewed) ...[
                    ReviewedBadge(booking),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (booking.canEditReview)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                actions.editReview(booking);
                              },
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Sửa đánh giá'),
                            ),
                          ),
                        if (booking.canEditReview) const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(context);
                              actions.deleteReview(booking);
                            },
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: const Text('Xoá'),
                            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ] else if (booking.noShow && booking.isCompleted) ...[
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Đơn không check-in nên không thể đánh giá.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.hintGrey),
                      ),
                    ),
                  ],

                  if (booking.canFileComplaint) ...[
                    ComplaintButton(
                      onPressed: () {
                        Navigator.pop(context);
                        actions.complain(booking);
                      },
                    ),
                    const SizedBox(height: 8),
                  ] else if (booking.isComplaintSent) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        children: [
                          const Text(
                            'Bạn đã gửi khiếu nại cho đơn này.',
                            style: TextStyle(color: AppTheme.hintGrey),
                          ),
                          // G11.K10: khiếu nại bị từ chối thanh toán bị bác → xem lý do của Admin ở "Khiếu nại của tôi".
                          if (booking.displayStatus == 'cancelled_owner_rejected')
                            TextButton(
                              onPressed: () {
                                Navigator.pop(context);
                                actions.openMyComplaints();
                              },
                              child: const Text('Xem kết quả khiếu nại'),
                            ),
                        ],
                      ),
                    ),
                  ],

                  // G11.G3: đơn đã hủy → banner đúng người hủy; các nút hành động đã ẩn (canCancel/canPay = false).
                  if (Booking.cancelBannerMessage(displayStatus: booking.displayStatus, nguoiHuy: booking.nguoiHuy) != null &&
                      booking.isCancelled)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: StatusBanner(
                        bottomBar: false,
                        message: Booking.cancelBannerMessage(
                          displayStatus: booking.displayStatus,
                          nguoiHuy: booking.nguoiHuy,
                        )!,
                      ),
                    ),

                  if (booking.canCancel)
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          actions.cancel(booking);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.danger,
                        ),
                        child: const Text('Hủy đặt sân'),
                      ),
                    ),

                  if (booking.canPay)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          actions.pay(booking);
                        },
                        child: Text(
                          booking.isPaymentRejected
                              ? 'Gửi lại ảnh chuyển khoản'
                              : 'Tiếp tục thanh toán trực tuyến',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ));
      },
    );
}
