import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/socket_service.dart';

/// Tải lại màn hình ngay khi server báo dữ liệu đã đổi (`du-lieu:doi`).
///
/// Socket chỉ là tín hiệu: [onChange] nên gọi lại REST. Gộp nhiều tín hiệu liên tiếp (debounce)
/// và tự tải lại khi socket nối lại sau lúc mất mạng.
///
/// - [loai]: các loại dữ liệu quan tâm — `lich`, `co-so`, `danh-gia`,
///   `khieu-nai`, `hoan-tien`, `dat-san`, `yeu-thich`.
/// - [khop]: lọc thêm theo payload (vd chỉ cơ sở đang xem: `(d) => d['maCoSo'] == id`).
///   Tín hiệu không có mã cụ thể (job hệ thống) luôn được tính là khớp.
class RealtimeReloader {
  final Set<String> loai;
  final bool Function(Map<String, dynamic> duLieu)? khop;
  final VoidCallback onChange;
  final Duration debounce;

  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _timer;

  RealtimeReloader({
    required Iterable<String> loai,
    required this.onChange,
    this.khop,
    this.debounce = const Duration(milliseconds: 350),
  }) : loai = loai.toSet() {
    _subs.add(SocketService.instance.on('du-lieu:doi').listen(_onSignal));
    _subs.add(SocketService.instance.on(SocketService.eventReconnected).listen((_) => _schedule()));
  }

  void _onSignal(dynamic raw) {
    if (raw is! Map) return;
    final data = raw.cast<String, dynamic>();
    if (!loai.contains((data['loai'] ?? '').toString())) return;
    final filter = khop;
    if (filter != null && !filter(data)) return;
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(debounce, onChange);
  }

  void dispose() {
    _timer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
  }
}

/// So khớp mã trong payload (server có thể trả số hoặc chuỗi). `null` ở payload = không giới hạn.
bool sameId(dynamic payloadValue, int? id) {
  if (payloadValue == null || id == null) return true;
  final parsed = payloadValue is num ? payloadValue.toInt() : int.tryParse('$payloadValue');
  return parsed == null || parsed == id;
}
