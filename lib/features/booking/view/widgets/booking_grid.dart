import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/booking/model/cell_state_model.dart';
import 'package:badminton_app/features/booking/model/schedule_model.dart';
import 'package:badminton_app/features/booking/view/widgets/booking_style.dart';
import 'package:badminton_app/features/booking/viewmodel/booking_viewmodel.dart';

/// Bảng lịch: cột tên sân cố định bên trái, phần giờ cuộn ngang ([hScroll]); mỗi ô chạm để chọn.
/// Chỉ vẽ theo [vm]; cuộn tới giờ hiện tại do màn cha điều khiển qua [hScroll].
class BookingGrid extends StatelessWidget {
  final BookingViewModel vm;
  final VenueSchedule schedule;
  final ScrollController hScroll;
  final void Function(CourtSchedule court, int start) onTapCell;

  const BookingGrid({
    super.key,
    required this.vm,
    required this.schedule,
    required this.hScroll,
    required this.onTapCell,
  });

  @override
  Widget build(BuildContext context) {
    final starts = vm.cellStarts;
    if (starts.isEmpty) {
      return const Center(child: Text('Chưa có khung giờ đặt được'));
    }

    final totalWidth = starts.length * BookingStyle.cellWidth;
    final endMinute = starts.last + vm.unit;

    return SingleChildScrollView(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cột tên sân cố định bên trái.
          Column(
            children: [
              _gridBox(width: BookingStyle.nameWidth, height: BookingStyle.headerHeight, showRight: false),
              for (final court in schedule.courts)
                _gridBox(
                  width: BookingStyle.nameWidth,
                  height: BookingStyle.rowHeight,
                  showRight: false,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        court.name,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: court.closed ? BookingStyle.lockedColor : Colors.black87,
                        ),
                      ),
                      if (court.closed)
                        const Text(
                          'Tạm đóng',
                          style: TextStyle(fontSize: 10, color: Colors.redAccent),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          // Phần giờ cuộn ngang.
          Expanded(
            child: SingleChildScrollView(
              controller: hScroll,
              scrollDirection: Axis.horizontal,
              child: Column(
                children: [
                  _buildTimeHeader(starts, totalWidth, endMinute),
                  for (final court in schedule.courts)
                    Row(
                      children: [
                        _gutterBox(),
                        for (final start in starts) _buildCell(court, start),
                        _gutterBox(leftLine: true),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Hàng giờ: mỗi nhãn đặt giữa đường kẻ dọc phân cách 2 cột (giờ bắt đầu của
  /// ô bên phải = giờ kết thúc của ô bên trái), kèm vạch nhỏ trên đường kẻ.
  Widget _buildTimeHeader(List<int> starts, double totalWidth, int endMinute) {
    final boundaries = [...starts, endMinute];
    return Container(
      width: totalWidth + BookingStyle.gutter * 2,
      height: BookingStyle.headerHeight,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: BookingStyle.lineColor)),
      ),
      child: Stack(
        children: [
          for (var i = 0; i < boundaries.length; i++) ...[
            Positioned(
              left: BookingStyle.gutter + i * BookingStyle.cellWidth,
              bottom: 0,
              child: Container(width: 1, height: 8, color: BookingStyle.lineColor),
            ),
            Positioned(
              left: i * BookingStyle.cellWidth,
              width: BookingStyle.labelWidth,
              top: 0,
              bottom: 8,
              child: Center(
                child: Text(
                  formatMinutesAsHm(boundaries[i]),
                  maxLines: 1,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Phần đệm hai đầu hàng để đường kẻ đầu/cuối thẳng hàng với nhãn giờ.
  Widget _gutterBox({bool leftLine = false}) {
    return Container(
      width: BookingStyle.gutter,
      height: BookingStyle.rowHeight,
      decoration: BoxDecoration(
        border: Border(
          left: leftLine ? const BorderSide(color: BookingStyle.lineColor) : BorderSide.none,
          bottom: const BorderSide(color: BookingStyle.lineColor),
        ),
      ),
    );
  }

  Widget _gridBox({
    required double width,
    required double height,
    Widget? child,
    Color? color,
    bool showRight = true,
    bool showLeft = false,
  }) {
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        border: Border(
          left: showLeft ? const BorderSide(color: BookingStyle.lineColor) : BorderSide.none,
          right: showRight ? const BorderSide(color: BookingStyle.lineColor) : BorderSide.none,
          bottom: const BorderSide(color: BookingStyle.lineColor),
        ),
      ),
      child: child,
    );
  }

  Widget _buildCell(CourtSchedule court, int start) {
    final state = vm.cellStateOf(court, start);
    final Color? color;
    switch (state) {
      case BookingCellState.closed:
        color = const Color(0xFFD8D8D8);
      case BookingCellState.booked:
        color = BookingStyle.bookedColor;
      case BookingCellState.locked:
        color = BookingStyle.lockedColor;
      case BookingCellState.past:
      case BookingCellState.noPrice:
        color = BookingStyle.pastColor;
      case BookingCellState.selected:
        color = AppTheme.primaryColor;
      case BookingCellState.free:
        color = null;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTapCell(court, start),
      child: _gridBox(
        width: BookingStyle.cellWidth,
        height: BookingStyle.rowHeight,
        color: color,
        showLeft: true,
        showRight: false,
        child: state == BookingCellState.selected
            ? const Icon(Icons.check, color: Colors.white, size: 20)
            : state == BookingCellState.closed
                ? const Icon(Icons.block, color: Colors.white70, size: 17)
                : null,
      ),
    );
  }
}
