import 'package:flutter/material.dart';
import 'package:badminton_app/core/session/auth_session.dart';
import 'package:badminton_app/core/session/authenticate_callback.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/venue/view/widgets/home_palette.dart';
import 'package:badminton_app/shared/unread_notification_source.dart';
import 'package:badminton_app/shared/user_avatar.dart';

/// Đầu Trang chủ: logo + ngày, chuông/chat, hoặc nút Đăng nhập/Đăng ký, hoặc thẻ tài khoản.
class HomeHeader extends StatelessWidget {
  final String dateLabel;
  final bool isLoggedIn;
  final String? loggedInName;
  final String? loggedInEmail;
  final AuthenticateCallback onAuthenticate;
  final VoidCallback onConfirmLogout;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenChats;

  const HomeHeader({
    super.key,
    required this.dateLabel,
    required this.isLoggedIn,
    required this.loggedInName,
    required this.loggedInEmail,
    required this.onAuthenticate,
    required this.onConfirmLogout,
    required this.onOpenNotifications,
    required this.onOpenChats,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 40, 18, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFDDF1E5), Color(0xFFF1F9F4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _topRow(),
          const SizedBox(height: 18),
          if (!isLoggedIn) _authButtons() else _accountCard(),
          const SizedBox(height: 13),
          const Text(
            'Tìm sân cầu lông phù hợp – Đặt lịch nhanh chóng!',
            style: TextStyle(color: AppTheme.ink, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _topRow() {
    return Row(
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Icon(Icons.sports_tennis, color: HomePalette.green, size: 37),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'BADMINTON BOOKING',
                style: TextStyle(
                  color: AppTheme.ink,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                dateLabel,
                style: const TextStyle(color: AppTheme.hintGrey, fontSize: 13),
              ),
            ],
          ),
        ),
        if (isLoggedIn)
          IconButton(
            tooltip: 'Trò chuyện',
            onPressed: onOpenChats,
            icon: const Icon(Icons.chat_bubble_outline, color: AppTheme.ink, size: 25),
          ),
        ListenableBuilder(
          listenable: UnreadNotificationSource.current,
          builder: (context, _) {
            final unread = isLoggedIn ? UnreadNotificationSource.current.unread : 0;
            return IconButton(
              tooltip: 'Thông báo',
              onPressed: onOpenNotifications,
              icon: Badge(
                isLabelVisible: unread > 0,
                label: Text(unread > 99 ? '99+' : '$unread'),
                child: const Icon(
                  Icons.notifications_none,
                  color: AppTheme.ink,
                  size: 27,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _authButtons() {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton(
            onPressed: () => onAuthenticate(false),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: const Text('ĐĂNG NHẬP', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton(
            onPressed: () => onAuthenticate(true),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.primaryColor,
              side: const BorderSide(color: AppTheme.primaryColor, width: 1.5),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: const Text('ĐĂNG KÝ', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _accountCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          // Ảnh đại diện thật của khách (không phải icon); tự cập nhật khi đổi ảnh ở Chỉnh sửa hồ sơ
          ValueListenableBuilder<AuthSession?>(
            valueListenable: CurrentSession.notifier,
            builder: (context, session, _) => UserAvatar(
              url: session?.avatarUrl,
              name: loggedInName ?? session?.fullName ?? '',
              radius: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loggedInName?.trim().isNotEmpty == true ? loggedInName! : 'Khách hàng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.ink, fontWeight: FontWeight.bold),
                ),
                Text(
                  loggedInEmail ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.hintGrey, fontSize: 11),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onConfirmLogout,
            child: const Text('Đăng xuất', style: TextStyle(color: AppTheme.primaryColor)),
          ),
        ],
      ),
    );
  }
}
