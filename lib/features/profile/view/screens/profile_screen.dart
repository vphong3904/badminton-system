import 'package:flutter/material.dart';

import 'package:badminton_app/features/profile/view/screens/change_password_screen.dart';
import 'package:badminton_app/features/profile/view/screens/edit_profile_screen.dart';
import 'package:badminton_app/features/profile/view/widgets/profile_avatar_picker.dart';
import 'package:badminton_app/features/profile/view/widgets/profile_tiles.dart';
import 'package:badminton_app/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/favorite_source.dart';
import 'package:badminton_app/shared/unread_notification_source.dart';

/// Màn Tài khoản khách hàng (FE-16). Chỉ vẽ giao diện; đổi ảnh đại diện ở [ProfileViewModel].
/// Spec: docs/agent/features/auth/screens.md
class ProfileScreen extends StatefulWidget {
  /// Mở màn "Sân yêu thích" (do `main.dart` lắp, tài khoản không import feature favorites).
  final VoidCallback? onOpenFavorites;

  final VoidCallback? onOpenHistory;

  /// Mở màn Thông báo.
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenChats;

  /// Số đơn đang chờ thanh toán, hiển thị cạnh "Lịch đặt sân của tôi".
  final int pendingPaymentCount;

  final bool? isLoggedIn;
  final String? displayName;
  final String? email;
  final String? phone;

  final Future<bool> Function(bool initialRegister)? onAuthenticate;
  final VoidCallback? onLogout;
  final VoidCallback? onProfileChanged;

  const ProfileScreen({
    super.key,
    this.onOpenFavorites,
    this.onOpenHistory,
    this.onOpenNotifications,
    this.onOpenChats,
    this.pendingPaymentCount = 0,
    this.isLoggedIn,
    this.displayName,
    this.email,
    this.phone,
    this.onAuthenticate,
    this.onLogout,
    this.onProfileChanged,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = ProfileViewModel();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  bool get _loggedIn => widget.isLoggedIn ?? false;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Tài khoản',
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        if (_loggedIn) _profileCard(context) else _guestCard(context),
        if (_loggedIn) ...[
          ProfileGroupTitle('ĐẶT SÂN'),
          if (widget.onOpenHistory != null)
            ProfileTile(
              icon: Icons.calendar_month_outlined,
              label: 'Lịch đặt sân của tôi',
              badge: widget.pendingPaymentCount > 0
                  ? '${widget.pendingPaymentCount} chờ thanh toán'
                  : null,
              onTap: widget.onOpenHistory!,
            ),
          _favoritesTile(context),
          if (widget.onOpenChats != null)
            ProfileTile(
              icon: Icons.chat_bubble_outline,
              label: 'Trò chuyện',
              onTap: widget.onOpenChats!,
            ),
          if (widget.onOpenNotifications != null)
            ListenableBuilder(
              listenable: UnreadNotificationSource.current,
              builder: (context, _) {
                final unread = UnreadNotificationSource.current.unread;
                return ProfileTile(
                  icon: Icons.notifications_outlined,
                  label: 'Thông báo',
                  badge: unread > 0 ? '$unread mới' : null,
                  onTap: widget.onOpenNotifications!,
                );
              },
            ),
          ProfileGroupTitle('TÀI KHOẢN & BẢO MẬT'),
          ProfileTile(
            icon: Icons.lock_outline,
            label: 'Đổi mật khẩu',
            onTap: () => _push(context, const ChangePasswordScreen()),
          ),
        ] else ...[
          // Khách chưa đăng nhập: chỉ hiện các mục dùng được không cần tài khoản.
          // Lịch đặt, trò chuyện, thông báo, đổi mật khẩu... chỉ hiện sau khi đăng nhập.
          ProfileGroupTitle('YÊU THÍCH'),
          _favoritesTile(context),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 2, 4, 0),
            child: Text(
              'Sân yêu thích được lưu ngay trên máy này và tự động đồng bộ với tài khoản của bạn khi đăng nhập.',
              style: TextStyle(fontSize: 12, height: 1.4, color: Colors.black54),
            ),
          ),
        ],
        ProfileGroupTitle('SẮP CÓ'),
        const ProfileComingSoonTile(icon: Icons.settings_outlined, label: 'Cài đặt'),
        const ProfileComingSoonTile(icon: Icons.help_outline, label: 'Trung tâm hỗ trợ'),
        if (_loggedIn) ...[
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _confirmLogout(context),
              icon: const Icon(Icons.logout),
              label: const Text('Đăng xuất'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(vertical: 13),
                side: BorderSide(color: Colors.red.shade300),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Center(
          child: Text('v0.1.0+1',
              style: TextStyle(color: Colors.grey, fontSize: 12)),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  /// Mục "Sân yêu thích": dùng được cả khi chưa đăng nhập (danh sách lưu trên máy).
  Widget _favoritesTile(BuildContext context) {
    return ListenableBuilder(
      listenable: FavoriteSource.current,
      builder: (context, _) {
        final count = FavoriteSource.current.count;
        return ProfileTile(
          icon: Icons.favorite_border,
          label: 'Sân yêu thích',
          badge: count > 0 ? '$count' : null,
          onTap: () => widget.onOpenFavorites?.call(),
        );
      },
    );
  }

  // ---------------- thẻ hồ sơ / khách ----------------

  String get _initial {
    final name = (widget.displayName ?? '').trim();
    return name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();
  }

  Widget _profileCard(BuildContext context) {
    final name = (widget.displayName ?? '').trim().isEmpty
        ? 'Khách hàng'
        : widget.displayName!.trim();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFDDF1E5),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ProfileAvatarPicker(viewModel: _vm, initial: _initial),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                    if ((widget.email ?? '').isNotEmpty)
                      _info(Icons.email_outlined, widget.email!),
                    if ((widget.phone ?? '').isNotEmpty)
                      _info(Icons.phone_outlined, widget.phone!),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute<bool>(
                    builder: (_) => EditProfileScreen(
                      initialName: widget.displayName ?? '',
                      initialPhone: widget.phone ?? '',
                      initialEmail: widget.email ?? '',
                    ),
                  ),
                );
                if (saved == true) widget.onProfileChanged?.call();
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Chỉnh sửa hồ sơ'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _info(IconData icon, String value) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Icon(icon, size: 15, color: profileGreen),
            const SizedBox(width: 6),
            Flexible(
              child: Text(value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: Colors.black87)),
            ),
          ],
        ),
      );

  Widget _guestCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFDDF1E5),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 32,
                backgroundColor: Colors.white,
                child: Icon(Icons.person_outline_rounded, size: 34, color: profileGreen),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Khách',
                      style:
                          TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Đăng nhập để đặt sân, tham gia nhóm và đồng bộ sân yêu thích.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.onAuthenticate != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => widget.onAuthenticate!(false),
                    child: const Text('Đăng nhập'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => widget.onAuthenticate!(true),
                    child: const Text('Đăng ký'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ---------------- danh sách mục ----------------

  void _push(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showConfirmBox(
      context,
      title: 'Bạn muốn đăng xuất?',
      message: 'Bạn sẽ cần đăng nhập lại để đặt sân và xem lịch đặt của mình.',
      confirmLabel: 'Đăng xuất',
      cancelLabel: 'Ở lại',
      danger: true,
    );
    if (confirmed) widget.onLogout?.call();
  }
}
