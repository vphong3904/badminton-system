import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/theme/app_theme.dart';

/// Dải cảnh báo khi socket mất kết nối / đang nối lại (ẩn khi đã kết nối).
class ChatConnectionBanner extends StatelessWidget {
  const ChatConnectionBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SocketStatus>(
      valueListenable: SocketService.instance.status,
      builder: (context, status, _) {
        final connected = status == SocketStatus.connected;
        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: connected
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  color: AppTheme.warningSoft,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.wifi_off_rounded, size: 16, color: AppTheme.warning),
                      const SizedBox(width: 8),
                      Text(
                        status == SocketStatus.reconnecting
                            ? 'Đang kết nối lại...'
                            : 'Mất kết nối, tin nhắn có thể đến chậm',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.ink,
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
