import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/shared/center_dialog.dart';

/// Lịch chọn ngày hiện ở GIỮA màn hình (tuần bắt đầu từ T2), dùng chung toàn app:
/// tìm kiếm, đặt sân, cộng đồng...
/// Trả về ngày đã chọn, hoặc null nếu đóng (nút X / Huỷ / chạm ra ngoài / Back).
///
/// [firstDate] mặc định là hôm nay; [lastDate] mặc định là 12 tháng sau hôm nay.
Future<DateTime?> showDatePickerDialog(
  BuildContext context, {
  DateTime? initial,
  DateTime? firstDate,
  DateTime? lastDate,
  String title = 'Chọn ngày',
}) {
  final today = _dateOnly(DateTime.now());
  final first = _dateOnly(firstDate ?? today);
  var last = _dateOnly(lastDate ?? DateTime(today.year, today.month + 12, today.day));
  if (last.isBefore(first)) last = first;

  return showCenterDialog<DateTime>(
    context,
    builder: (_) => _DatePickerDialog(
      initial: initial,
      first: first,
      last: last,
      title: title,
    ),
  );
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

class _DatePickerDialog extends StatefulWidget {
  final DateTime? initial;
  final DateTime first;
  final DateTime last;
  final String title;

  const _DatePickerDialog({
    required this.initial,
    required this.first,
    required this.last,
    required this.title,
  });

  @override
  State<_DatePickerDialog> createState() => _DatePickerDialogState();
}

class _DatePickerDialogState extends State<_DatePickerDialog> {
  static const _weekdayLabels = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  late final DateTime today;
  late DateTime selected;
  late DateTime visibleMonth; // luôn là ngày 1 của tháng

  @override
  void initState() {
    super.initState();
    today = _dateOnly(DateTime.now());

    var init = widget.initial == null ? today : _dateOnly(widget.initial!);
    if (init.isBefore(widget.first)) init = widget.first;
    if (init.isAfter(widget.last)) init = widget.last;
    selected = init;
    visibleMonth = DateTime(selected.year, selected.month);
  }

  bool get canGoPrev =>
      visibleMonth.isAfter(DateTime(widget.first.year, widget.first.month));

  bool get canGoNext =>
      visibleMonth.isBefore(DateTime(widget.last.year, widget.last.month));

  bool _inRange(DateTime d) => !d.isBefore(widget.first) && !d.isAfter(widget.last);

  void _changeMonth(int delta) {
    setState(() {
      visibleMonth = DateTime(visibleMonth.year, visibleMonth.month + delta);
    });
  }

  /// 5–6 hàng x 7 cột, bắt đầu từ thứ hai.
  List<DateTime> get cells {
    final first = visibleMonth;
    final offset = first.weekday - 1; // Thứ hai = 0
    final daysInMonth = DateTime(first.year, first.month + 1, 0).day;
    final rows = ((offset + daysInMonth) / 7).ceil();

    // Dùng constructor DateTime (ngày có thể âm/tràn) để tránh lệch giờ do múi giờ.
    return List.generate(
      rows * 7,
      (i) => DateTime(first.year, first.month, 1 - offset + i),
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = cells;

    return CenterDialogShell(
      title: widget.title,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildMonthBar(),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final label in _weekdayLabels)
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          color: AppTheme.hintGrey,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (var row = 0; row < days.length ~/ 7; row++)
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(child: _buildDayCell(days[row * 7 + col])),
                ],
              ),
            if (_inRange(today))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => setState(() {
                    selected = today;
                    visibleMonth = DateTime(today.year, today.month);
                  }),
                  child: const Text(
                    'Hôm nay',
                    style: TextStyle(fontSize: 13, color: AppTheme.primaryColor),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            CenterDialogActions(onConfirm: () => Navigator.pop(context, selected)),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: 'Tháng trước',
          visualDensity: VisualDensity.compact,
          onPressed: canGoPrev ? () => _changeMonth(-1) : null,
          icon: const Icon(Icons.chevron_left, size: 24),
        ),
        Text(
          'Tháng ${visibleMonth.month} năm ${visibleMonth.year}',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        IconButton(
          tooltip: 'Tháng sau',
          visualDensity: VisualDensity.compact,
          onPressed: canGoNext ? () => _changeMonth(1) : null,
          icon: const Icon(Icons.chevron_right, size: 24),
        ),
      ],
    );
  }

  Widget _buildDayCell(DateTime day) {
    final inMonth = day.month == visibleMonth.month;
    final enabled = inMonth && _inRange(day);
    final isSelected = day == selected && inMonth;
    final isToday = day == today && inMonth;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? () => setState(() => selected = day) : null,
      child: Container(
        height: 38,
        margin: const EdgeInsets.all(1.5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryColor : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isToday && !isSelected
              ? Border.all(color: AppTheme.primaryColor)
              : null,
        ),
        child: Text(
          inMonth ? '${day.day}' : '',
          style: TextStyle(
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
            color: isSelected
                ? Colors.white
                : enabled
                ? const Color(0xFF1F2937)
                : const Color(0xFFB4B8BE),
          ),
        ),
      ),
    );
  }
}
