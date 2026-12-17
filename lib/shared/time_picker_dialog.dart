import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/shared/center_dialog.dart';

/// Hộp chọn giờ dạng bánh xe cuộn (24 giờ) hiện ở GIỮA màn hình. Trả về TimeOfDay hoặc null.
///
/// [minuteStep] = 30 (mặc định): phút chỉ có 00 và 30, vì đặt sân và bài tìm người chơi
/// chỉ nhận khung giờ theo mốc 30 phút. [minuteStep] = 1: cho chọn mọi phút 00–59
/// (chỉ dùng cho tìm kiếm lịch trống, BE tự mở rộng ra mốc 30 phút bao trùm).
/// Không có [initial] thì mặc định là giờ hiện tại.
Future<TimeOfDay?> showTimePickerDialog(
  BuildContext context, {
  TimeOfDay? initial,
  String title = 'Chọn thời gian',
  int minuteStep = 30,
}) {
  assert(60 % minuteStep == 0, 'minuteStep phải chia hết 60');
  return showCenterDialog<TimeOfDay>(
    context,
    builder: (_) => _TimePickerDialog(
      initial: _snapToStep(initial ?? TimeOfDay.now(), minuteStep),
      title: title,
      minuteStep: minuteStep,
    ),
  );
}

/// Làm tròn xuống bội của [step] phút (step 30: 07:13 -> 07:00, 07:45 -> 07:30; step 1: giữ nguyên).
TimeOfDay _snapToStep(TimeOfDay t, int step) =>
    TimeOfDay(hour: t.hour, minute: (t.minute ~/ step) * step);

class _TimePickerDialog extends StatefulWidget {
  final TimeOfDay initial;
  final String title;
  final int minuteStep;
  const _TimePickerDialog({
    required this.initial,
    required this.title,
    required this.minuteStep,
  });

  @override
  State<_TimePickerDialog> createState() => _TimePickerDialogState();
}

class _TimePickerDialogState extends State<_TimePickerDialog> {
  static const double _itemExtent = 40;
  int get _minuteStep => widget.minuteStep;

  late final FixedExtentScrollController _hourController;
  late final FixedExtentScrollController _minuteController;
  late int hour;
  late int minute;

  @override
  void initState() {
    super.initState();
    hour = widget.initial.hour;
    minute = widget.initial.minute;
    _hourController = FixedExtentScrollController(initialItem: hour);
    _minuteController = FixedExtentScrollController(
      initialItem: minute ~/ _minuteStep,
    );
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required int step,
    required int current,
    required ValueChanged<int> onChanged,
    bool loop = true,
  }) {
    final items = List.generate(count, (i) {
      final value = i * step;
      final isCurrent = value == current;

      return Center(
        child: Text(
          value.toString().padLeft(2, '0'),
          style: TextStyle(
            fontSize: isCurrent ? 24 : 18,
            fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
            color: isCurrent ? const Color(0xFF1F2937) : const Color(0xFFA9ADB3),
          ),
        ),
      );
    });

    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: _itemExtent,
      diameterRatio: 4,
      perspective: 0.001,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: (index) => onChanged((index % count) * step),
      // loop = false: chỉ hiện 1 lần (vd phút 00, 30), không lặp vòng; nhiều phút (step < 30) thì cuộn vòng.
      childDelegate: loop
          ? ListWheelChildLoopingListDelegate(children: items)
          : ListWheelChildListDelegate(children: items),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CenterDialogShell(
      title: widget.title,
      maxWidth: 320,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: _itemExtent * 5,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Dải nền làm nổi bật giá trị đang chọn.
                  Row(
                    children: [
                      Expanded(child: _highlight()),
                      const SizedBox(
                        width: 24,
                        child: Center(
                          child: Text(
                            ':',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: _highlight()),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _wheel(
                          controller: _hourController,
                          count: 24,
                          step: 1,
                          current: hour,
                          onChanged: (v) => setState(() => hour = v),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: _wheel(
                          controller: _minuteController,
                          count: 60 ~/ _minuteStep,
                          step: _minuteStep,
                          loop: _minuteStep < 30,
                          current: minute,
                          onChanged: (v) => setState(() => minute = v),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            CenterDialogActions(
              onConfirm: () =>
                  Navigator.pop(context, TimeOfDay(hour: hour, minute: minute)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _highlight() => Container(
    height: _itemExtent,
    decoration: BoxDecoration(
      color: AppTheme.mintSoft,
      borderRadius: BorderRadius.circular(10),
    ),
  );
}
