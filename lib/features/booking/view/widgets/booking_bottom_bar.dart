import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/booking/model/booking_cluster_model.dart';
import 'package:badminton_app/features/booking/view/widgets/booking_style.dart';
import 'package:badminton_app/features/booking/viewmodel/booking_viewmodel.dart';

/// Thanh đáy màn lịch: tóm tắt phần đã chọn (số cụm · tổng giờ · tổng tiền), danh sách cụm
/// (cụm ngắn hơn tối thiểu tô đỏ) và nút "Đặt lịch".
class BookingBottomBar extends StatelessWidget {
  final BookingSelectionSummary summary;

  /// Số phút đặt tối thiểu của cơ sở (tính theo cụm).
  final int minMinutes;
  final VoidCallback onClear;
  final VoidCallback onConfirm;

  const BookingBottomBar({
    super.key,
    required this.summary,
    required this.minMinutes,
    required this.onClear,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final clusters = summary.clusters;
    final hasSelection = summary.hasSelection;
    final totalMinutes = summary.totalMinutes;
    final total = summary.totalPrice;
    final priceMissing = summary.priceMissing;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasSelection) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Đã chọn ${clusters.length} cụm · ${formatTotalHours(totalMinutes)}'
                    '${priceMissing ? '' : ' · ${formatMoney(total)}'}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                TextButton(
                  onPressed: () => onClear(),
                  child: const Text('Bỏ chọn'),
                ),
              ],
            ),
            // Cụm sau gộp: cụm ngắn hơn tối thiểu tô đỏ để khách chọn thêm giờ trước khi đặt.
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 92),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final cluster in clusters)
                      _clusterLine(cluster, tooShort: cluster.minutes < minMinutes,
                          minMinutes: minMinutes),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: hasSelection ? onConfirm : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFBDBDBD),
                disabledForegroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                'Đặt lịch',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _clusterLine(
    BookingCluster cluster, {
    required bool tooShort,
    required int minMinutes,
  }) {
    final color = tooShort ? BookingStyle.bookedColor : Colors.black87;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        '${cluster.courtName} · ${formatHourLabel(cluster.startMinute)} - '
        '${formatHourLabel(cluster.endMinute)} · ${cluster.minutes} phút'
        '${tooShort ? ' (cần tối thiểu $minMinutes phút)' : ''}',
        style: TextStyle(fontSize: 13, color: color),
      ),
    );
  }
}
