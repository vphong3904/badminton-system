import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/chat/view/screens/community_chat_list_screen.dart';
import 'package:badminton_app/features/community/posts/view/screens/player_post_form_screen.dart';
import 'package:badminton_app/features/community/teams/view/screens/team_form_screen.dart';
import 'package:badminton_app/features/community/posts/view/screens/player_posts_tab.dart';
import 'package:badminton_app/features/community/teams/view/screens/team_groups_tab.dart';
import 'package:badminton_app/features/community/viewmodel/community_viewmodel.dart';
import 'package:badminton_app/shared/login_gate.dart';
import 'package:badminton_app/shared/unread_badge.dart';

/// Màn Cộng đồng: Tìm người chơi · Đội nhóm.
/// Không nhận danh sách cơ sở vì G8 đã chốt bỏ lọc/chọn Cơ sở ở toàn bộ màn này.
///
/// Màn này tự vẽ phần đầu xanh (kể cả chừa chỗ cho thanh trạng thái), nên
/// `main.dart` không bọc nó trong SafeArea phía trên.
class CommunityScreen extends StatefulWidget {
  final Future<bool> Function() requireLogin;
  final bool active;
  final bool isLoggedIn;

  const CommunityScreen({
    super.key,
    required this.requireLogin,
    this.active = false,
    this.isLoggedIn = false,
  });

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  int _selectedTab = 0;
  int _refreshNonce = 0;

  /// G18.E5: tổng tin chưa đọc của mọi phòng (hiện trên icon Trò chuyện) do ViewModel giữ + nghe socket.
  late final CommunityViewModel _vm;

  static const List<({IconData icon, String label, String subtitle})> _items = [
    (
      icon: Icons.sports_tennis_outlined,
      label: 'Tìm đồng đội',
      subtitle: 'Ghép kèo nhanh, tìm bạn cùng trình độ',
    ),
    (
      icon: Icons.groups_outlined,
      label: 'Đội nhóm',
      subtitle: 'Lập nhóm, kết nối người chơi quanh bạn',
    ),
  ];

  @override
  void initState() {
    super.initState();
    // Khách chưa đăng nhập mở thẳng "Đội nhóm" (xem được không cần tài khoản);
    // "Tìm đồng đội" cần đăng nhập nên chỉ là tab đầu khi đã có tài khoản.
    _selectedTab = widget.isLoggedIn ? 0 : 1;
    _tabs = TabController(
      length: _items.length,
      vsync: this,
      initialIndex: _selectedTab,
    );
    _tabs.addListener(_onTabChanged);
    _vm = CommunityViewModel(isLoggedIn: widget.isLoggedIn);
  }

  @override
  void didUpdateWidget(covariant CommunityScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _vm.setLoggedIn(widget.isLoggedIn);
  }

  void _onTabChanged() {
    if (_selectedTab == _tabs.index) return;
    setState(() => _selectedTab = _tabs.index);
  }

  @override
  void dispose() {
    _vm.dispose();
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _openChats() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => const CommunityChatListScreen()),
    );
    _vm.reloadUnread();
  }

  Future<void> _create() async {
    // Tạo bài / tạo nhóm cần tài khoản: khách bấm thì hiện thông báo yêu cầu đăng nhập.
    if (!_vm.hasToken) {
      final ok = await LoginGate.ensure(
        context,
        message: _selectedTab == 1
            ? 'Đăng nhập để tạo nhóm của riêng bạn.'
            : 'Đăng nhập để đăng bài tìm người chơi.',
      );
      if (!ok || !mounted) return;
    }
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => _selectedTab == 0
            ? const PlayerPostFormScreen()
            : const TeamFormScreen(),
      ),
    );
    if (result == true && mounted) setState(() => _refreshNonce++);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: _vm, builder: (context, _) => _buildScaffold());
  }

  Widget _buildScaffold() {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      // Khách vẫn thấy nút; bấm vào sẽ hiện thông báo yêu cầu đăng nhập.
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _create,
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.add_rounded),
        label: Text(
          _selectedTab == 1 ? 'Tạo nhóm' : 'Tạo bài',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          _buildHeader(MediaQuery.paddingOf(context).top),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                PlayerPostsTab(
                  key: ValueKey('posts-$_refreshNonce'),
                  active: widget.active && _selectedTab == 0,
                  isLoggedIn: widget.isLoggedIn,
                  requireLogin: widget.requireLogin,
                ),
                TeamGroupsTab(
                  key: ValueKey('teams-$_refreshNonce'),
                  active: widget.active && _selectedTab == 1,
                  isLoggedIn: widget.isLoggedIn,
                  requireLogin: widget.requireLogin,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(double topInset) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, topInset + 8, 16, 10),
      decoration: const BoxDecoration(
        color: AppTheme.primaryColor,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cộng đồng',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Text(
                        _items[_selectedTab].subtitle,
                        key: ValueKey<int>(_selectedTab),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.isLoggedIn)
                Tooltip(
                  message: 'Trò chuyện',
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _openChats,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            const Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                            if (_vm.totalUnread > 0)
                              Positioned(top: -4, right: -4, child: UnreadBadge(_vm.totalUnread)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildPillTabs(),
        ],
      ),
    );
  }

  Widget _buildPillTabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _items.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _tabs.animateTo(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: i == _selectedTab ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _items[i].icon,
                        size: 17,
                        color: i == _selectedTab
                            ? AppTheme.primaryColor
                            : Colors.white,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          _items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: i == _selectedTab
                                ? AppTheme.primaryColor
                                : Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
