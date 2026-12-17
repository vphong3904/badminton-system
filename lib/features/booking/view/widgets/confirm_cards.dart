import 'package:flutter/material.dart';

import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/booking/model/schedule_model.dart';
import 'package:badminton_app/features/booking/view/widgets/confirm_style.dart';
import 'package:badminton_app/features/booking/viewmodel/booking_confirm_viewmodel.dart';

/// Thẻ trắng có tiêu đề + icon xanh, chứa các dòng thông tin.
class ConfirmSectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<Widget> children;

  const ConfirmSectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ConfirmStyle.card,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: ConfirmStyle.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: ConfirmStyle.green, size: 18),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  color: ConfirmStyle.green,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

/// Một dòng "nhãn: giá trị" (giá trị in đậm).
class ConfirmKv extends StatelessWidget {
  final String label;
  final String value;

  const ConfirmKv(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: const TextStyle(color: ConfirmStyle.muted, fontSize: 13.5),
        children: [
          TextSpan(text: label),
          TextSpan(
            text: value,
            style: const TextStyle(fontWeight: FontWeight.w700, color: ConfirmStyle.ink),
          ),
        ],
      ),
    );
  }
}

/// Thẻ "Thông tin sân".
class ConfirmVenueCard extends StatelessWidget {
  final VenueSchedule schedule;

  const ConfirmVenueCard({super.key, required this.schedule});

  @override
  Widget build(BuildContext context) {
    return ConfirmSectionCard(
      icon: Icons.map_outlined,
      title: 'Thông tin sân',
      children: [
        ConfirmKv('Tên CLB: ', schedule.name),
        const SizedBox(height: 8),
        ConfirmKv('Địa chỉ: ', schedule.address),
      ],
    );
  }
}

/// Thẻ "Thông tin lịch đặt": ngày, từng cụm kèm giá, tổng giờ, tổng tiền.
class ConfirmBookingCard extends StatelessWidget {
  final BookingConfirmViewModel vm;

  const ConfirmBookingCard({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final schedule = vm.schedule;
    final lines = <Widget>[];
    for (final cluster in vm.clusters) {
      final price = vm.priceOf(cluster);
      lines.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text.rich(
            TextSpan(
              style: const TextStyle(color: ConfirmStyle.ink, fontSize: 13.5),
              children: [
                TextSpan(
                  text: '- ${cluster.courtName}: '
                      '${formatHourLabel(cluster.startMinute)} - ${formatHourLabel(cluster.endMinute)}'
                      ' (${cluster.minutes} phút)',
                ),
                if (price != null) ...[
                  const TextSpan(text: ' | '),
                  TextSpan(
                    text: formatMoney(price),
                    style: const TextStyle(color: ConfirmStyle.green, fontWeight: FontWeight.w700),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    final totalMinutes = vm.totalMinutes;

    return ConfirmSectionCard(
      icon: Icons.confirmation_number_outlined,
      title: 'Thông tin lịch đặt',
      children: [
        ConfirmKv('Ngày: ', formatDate(vm.date)),
        const SizedBox(height: 8),
        ...lines,
        const SizedBox(height: 8),
        ConfirmKv('Đối tượng: ', 'Bảng giá niêm yết'),
        const SizedBox(height: 8),
        ConfirmKv('Tổng giờ: ', formatTotalHours(totalMinutes)),
        const SizedBox(height: 8),
        ConfirmKv('Tổng tiền: ', formatMoney(vm.totalPrice)),
        const SizedBox(height: 4),
        const Text(
          'Thanh toán một lần cho tất cả các khung trên (một mã QR). '
          'Số tiền cuối cùng do hệ thống tính khi đặt.',
          style: TextStyle(color: ConfirmStyle.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        ConfirmKv('Đặt tối thiểu: ', '${schedule.minMinutes} phút'),
      ],
    );
  }
}
