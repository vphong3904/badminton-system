import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

/// Thanh nhập tin ở đáy màn chat. [blocked] (phòng chỉ xem / đã bị gỡ) → thay ô nhập bằng dòng thông báo [blockedReason].
class ChatInputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool blocked;
  final String? blockedReason;
  final bool sending;
  final VoidCallback onSend;

  const ChatInputBar({
    super.key,
    required this.controller,
    required this.blocked,
    required this.blockedReason,
    required this.sending,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    const shadow = [
      BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, -2)),
    ];
    if (blocked) {
      return Container(
        width: double.infinity,
        decoration: const BoxDecoration(color: Colors.white, boxShadow: shadow),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const IconTile(icon: Icons.lock_outline_rounded, size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    blockedReason ?? 'Phòng chat chỉ còn quyền xem.',
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: AppTheme.hintGrey,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      decoration: const BoxDecoration(color: Colors.white, boxShadow: shadow),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Nhập tin nhắn...',
                  hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                  filled: true,
                  fillColor: AppTheme.backgroundColor,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final can = value.text.trim().isNotEmpty && !sending;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: can ? AppTheme.primaryColor : AppTheme.mintSoft,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: can ? onSend : null,
                      child: Center(
                        child: sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Icon(
                                Icons.send_rounded,
                                size: 21,
                                color: can
                                    ? Colors.white
                                    : AppTheme.primaryColor.withValues(alpha: 0.5),
                              ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
