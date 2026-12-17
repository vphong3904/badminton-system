import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/complaint/model/complaint_model.dart';

String _fmt(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)} ${two(d.day)}/${two(d.month)}/${d.year}';
}

/// Thẻ một khiếu nại trong "Khiếu nại của tôi": lý do, đơn, trạng thái và kết quả xử lý của quản trị viên.
class ComplaintCard extends StatelessWidget {
  const ComplaintCard({super.key, required this.item});

  final ComplaintItem item;

  @override
  Widget build(BuildContext context) {
    final (color, soft, icon) = switch (item.status) {
      ComplaintStatus.pending => (AppTheme.warning, AppTheme.warningSoft, Icons.hourglass_top_rounded),
      ComplaintStatus.upheld => (AppTheme.primaryColor, AppTheme.mintSoft, Icons.check_circle_outline),
      ComplaintStatus.rejected => (AppTheme.hintGrey, const Color(0xFFF3F4F6), Icons.info_outline),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.mintLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(item.kindLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink)),
              ),
              Text(item.displayCode, style: const TextStyle(color: AppTheme.hintGrey, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 4),
          Text('${item.venueName} · Đơn ${item.bookingCode}',
              style: const TextStyle(color: AppTheme.hintGrey, fontSize: 13)),
          const SizedBox(height: 8),
          Text(item.content, maxLines: 4, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.ink)),
          const SizedBox(height: 4),
          Text('Gửi lúc ${_fmt(item.createdAt)}', style: const TextStyle(color: AppTheme.hintGrey, fontSize: 12)),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(item.statusLabel,
                        style: TextStyle(fontWeight: FontWeight.w700, color: color)),
                  ),
                ]),
                if (item.status != ComplaintStatus.pending) ...[
                  if (item.resolvedAt != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Xử lý lúc ${_fmt(item.resolvedAt)}',
                          style: const TextStyle(color: AppTheme.hintGrey, fontSize: 12)),
                    ),
                  if (item.adminNote != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Lý do: ${item.adminNote}', style: const TextStyle(color: AppTheme.ink)),
                    ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('Quản trị viên đang xem xét. Bạn sẽ nhận thông báo khi có kết quả.',
                        style: TextStyle(color: AppTheme.hintGrey, fontSize: 12)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
