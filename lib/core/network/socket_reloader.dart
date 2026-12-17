import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/socket_service.dart';

/// Socket chỉ làm tín hiệu; dữ liệu danh sách luôn được tải lại từ REST.
class SocketReloader {
  final List<String> events;
  final VoidCallback onChange;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _debounce;

  SocketReloader({required this.events, required this.onChange}) {
    for (final event in <String>[...events, SocketService.eventReconnected]) {
      _subscriptions.add(
        SocketService.instance.on(event).listen((_) => _schedule()),
      );
    }
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), onChange);
  }

  void dispose() {
    _debounce?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }
}
