import 'package:flutter/material.dart';

import 'package:badminton_app/core/time/countdown_ticker.dart';
import 'package:badminton_app/core/time/server_clock.dart';

/// G11.J8.7: dòng đếm ngược gọn "Còn mm:ss để chủ sân duyệt" cho thẻ đơn chờ duyệt (Lịch đặt).
///
/// - Tính từ [deadlineEpochMs] (`hanXacNhanEpochMs`) và giờ máy chủ (`ServerClock`), không dùng đồng hồ máy.
/// - Dùng chung bộ đếm [CountdownTicker]; widget không tự giữ `Timer`.
/// - Về 0: hiện "Đang cập nhật…" và gọi [onZero] đúng một lần (để màn hình tải lại từ máy chủ);
///   KHÔNG tự đổi trạng thái đơn ở app.
class ConfirmCountdownText extends StatefulWidget {
  final int? deadlineEpochMs;
  final VoidCallback? onZero;
  final TextStyle? style;

  const ConfirmCountdownText({
    super.key,
    required this.deadlineEpochMs,
    this.onZero,
    this.style,
  });

  /// `mm:ss`, hoặc `h:mm:ss` khi từ 1 giờ trở lên.
  static String format(int seconds) {
    final h = seconds ~/ 3600;
    final m = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  State<ConfirmCountdownText> createState() => _ConfirmCountdownTextState();
}

class _ConfirmCountdownTextState extends State<ConfirmCountdownText> {
  int? _seconds;
  bool _zeroFired = false;

  @override
  void initState() {
    super.initState();
    _seconds = ServerClock.secondsUntil(widget.deadlineEpochMs);
    CountdownTicker.acquire();
    CountdownTicker.tick.addListener(_onTick);
    _checkZero();
  }

  @override
  void didUpdateWidget(covariant ConfirmCountdownText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadlineEpochMs != widget.deadlineEpochMs) {
      _zeroFired = false; // hạn mới (tải lại danh sách) → được báo về 0 lần nữa
      _seconds = ServerClock.secondsUntil(widget.deadlineEpochMs);
      _checkZero();
    }
  }

  @override
  void dispose() {
    CountdownTicker.tick.removeListener(_onTick);
    CountdownTicker.release();
    super.dispose();
  }

  void _onTick() {
    final next = ServerClock.secondsUntil(widget.deadlineEpochMs);
    if (next == _seconds) return;
    if (mounted) setState(() => _seconds = next);
    _checkZero();
  }

  void _checkZero() {
    if (_seconds != 0 || _zeroFired) return;
    _zeroFired = true;
    // Sau khung hình hiện tại để không gọi setState của màn cha giữa lúc đang dựng.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onZero?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final seconds = _seconds;
    if (seconds == null) return const SizedBox.shrink();
    return Text(
      seconds > 0 ? 'Còn ${ConfirmCountdownText.format(seconds)} để chủ sân duyệt' : 'Đang cập nhật…',
      style: widget.style ??
          const TextStyle(color: Color(0xFFE67E00), fontSize: 12.5, fontWeight: FontWeight.w700),
    );
  }
}
