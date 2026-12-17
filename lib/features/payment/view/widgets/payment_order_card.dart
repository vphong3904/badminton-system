import 'package:flutter/material.dart';

import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/core/utils/time_utils.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/view/widgets/payment_common.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Thẻ thông tin đơn: SĐT, mã đơn, chi tiết giờ/sân, tổng đơn, số cần thanh toán.
class PaymentOrderCard extends StatelessWidget {
  final Booking booking;
  final Invoice invoice;

  const PaymentOrderCard({super.key, required this.booking, required this.invoice});

  @override
  Widget build(BuildContext context) {
    final start = parseHm(booking.timeSlot);
    final end = start + booking.durationMinutes;
    final phone = booking.contactPhone ?? CurrentSession.current?.phone ?? '';
    final courtName = booking.courtName ?? booking.court.name;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        children: [
          if (phone.isNotEmpty) PaymentInfoRow(icon: Icons.phone_outlined, label: 'SĐT', value: phone),
          PaymentInfoRow(icon: Icons.emoji_events_outlined, label: 'Mã đơn', value: '#${invoice.orderCode}'),
          PaymentInfoRow(
            icon: Icons.calendar_month,
            label: 'Chi tiết đơn',
            value: '${formatDate(booking.date)}\n'
                '   - $courtName: ${formatHourLabel(start)} - ${formatHourLabel(end)}',
          ),
          PaymentInfoRow(icon: Icons.payments_outlined, label: 'Tổng đơn', value: formatMoney(invoice.amount)),
          PaymentInfoRow(
            icon: Icons.savings_outlined,
            label: 'Cần thanh toán',
            value: formatMoney(invoice.isPaid ? 0 : invoice.amount),
          ),
        ],
      ),
    );
  }
}
