import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show ApiException;
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/network_error.dart';

/// Thông báo cho khách ở màn Lịch đặt (toast, thẻ lỗi kết nối). Dùng context của màn, không phải của sheet.
class HistoryFeedback {
  HistoryFeedback({required this.contextOf, required this.isMounted});

  final BuildContext Function() contextOf;
  final bool Function() isMounted;

  void message(String value, {MessageKind kind = MessageKind.info}) {
    if (!isMounted()) return;
    showAppToast(contextOf(), value, kind: kind);
  }

  /// Lỗi của nút hành động (G11.I12): lỗi kết nối → thẻ + banner đỏ đáy (Thử lại nếu có [onRetry]);
  /// lỗi nghiệp vụ → thông báo như cũ.
  void actionError(ApiException error, {VoidCallback? onRetry, MessageKind kind = MessageKind.info}) {
    if (!isMounted()) return;
    if (error.isConnectionError) {
      handleNetworkError(contextOf(), error, onRetry: onRetry);
    } else {
      message(error.message, kind: kind);
    }
  }
}
