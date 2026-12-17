import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorKind;
import 'package:badminton_app/features/community/chat/view/screens/community_chat_screen.dart';
import 'package:badminton_app/features/community/posts/model/player_post_model.dart';
import 'package:badminton_app/features/community/posts/view/screens/player_post_detail_screen.dart';
import 'package:badminton_app/features/community/posts/view/widgets/player_post_cards.dart';
import 'package:badminton_app/features/community/posts/viewmodel/player_posts_tab_viewmodel.dart';
import 'package:badminton_app/shared/community/community_common.dart';
import 'package:badminton_app/shared/community/community_filter.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/model/community_filter_model.dart';
import 'package:badminton_app/shared/network_error.dart';

class PlayerPostsTab extends StatefulWidget {
  final bool active;
  final bool isLoggedIn;
  final Future<bool> Function() requireLogin;

  const PlayerPostsTab({
    super.key,
    required this.active,
    required this.isLoggedIn,
    required this.requireLogin,
  });

  @override
  State<PlayerPostsTab> createState() => _PlayerPostsTabState();
}

class _PlayerPostsTabState extends State<PlayerPostsTab> with AutomaticKeepAliveClientMixin {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scroll = ScrollController();
  late final PlayerPostsTabViewModel _vm;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _vm = PlayerPostsTabViewModel();
    _searchController.addListener(() => _vm.onQueryChanged(_searchController.text));
    _scroll.addListener(_onScroll);
    _vm.syncInputs(active: widget.active, isLoggedIn: widget.isLoggedIn);
  }

  @override
  void didUpdateWidget(covariant PlayerPostsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _vm.syncInputs(active: widget.active, isLoggedIn: widget.isLoggedIn);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchController.dispose();
    _vm.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _vm.mine) return;
    if (_scroll.position.extentAfter < 400) _vm.loadMore();
  }

  Future<void> _changeMine(bool value) async {
    if (value && !widget.isLoggedIn) {
      final allowed = await widget.requireLogin();
      if (!allowed || !mounted) return;
    }
    _vm.setMine(value);
  }

  Future<void> _openPost(int id) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => PlayerPostDetailScreen(postId: id)),
    );
    if (mounted) _vm.load(silent: true);
  }

  Future<void> _openChat(MyPostItem item) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CommunityChatScreen(
          roomId: item.roomId,
          title: item.title,
          kind: 'player_post',
          contentId: item.id,
        ),
      ),
    );
    if (mounted) _vm.load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: PillSwitch(
              labels: const ['Đang tìm đồng đội', 'Của tôi'],
              index: _vm.mine ? 1 : 0,
              onChanged: (value) => _changeMine(value == 1),
            ),
          ),
          if (!_vm.mine)
            CommunitySearchFilterBar(
              controller: _searchController,
              hint: 'Tìm theo tiêu đề, khu vực...',
              onSubmitted: _vm.submitSearch,
              // Bộ trường lọc riêng của tab bài đăng.
              fields: const [
                CommunityFilterField.area(),
                CommunityFilterField.date(),
                CommunityFilterField.timeSlots(),
                CommunityFilterField.level(),
              ],
              values: {
                'level': _vm.level,
                'date': _vm.date,
                'area': _vm.area,
                'timeSlots': _vm.timeSlots,
              },
              onApply: (v) => _vm.applyFilters(
                level: v['level'] as LevelRange,
                date: v['date'] as DateTime?,
                area: v['area'] as CommunityArea,
                timeSlots: v['timeSlots'] as Set<String>,
              ),
            ),
          Expanded(
            child: NetworkErrorFrame(
              kind: widget.isLoggedIn && !_vm.loading ? _vm.netKind : null,
              child: _buildList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (!widget.isLoggedIn) {
      return CommunityStateView(
        icon: Icons.groups_outlined,
        title: 'Đăng nhập để tìm bạn chơi',
        message: 'Xem các kèo đang tuyển người và tham gia nhóm chat ngay.',
        actionLabel: 'Đăng nhập',
        onAction: () async {
          await widget.requireLogin();
          if (mounted && widget.isLoggedIn) _vm.load();
        },
      );
    }
    if (_vm.loading) return const SkeletonList();
    final currentEmpty = _vm.currentEmpty;
    final netKind = _vm.netKind;
    if (netKind != null && currentEmpty) {
      return NetworkErrorScroll(kind: netKind, onRefresh: () => _vm.load());
    }
    // Có dữ liệu mà tải lại lỗi: thẻ lỗi nằm đầu danh sách (Thử lại chỉ với lỗi máy chủ, Q15).
    final notice = netKind == null
        ? null
        : NetworkErrorNotice(
            kind: netKind,
            showRetry: netKind == NetworkErrorKind.server,
            onRetry: () => _vm.load(),
          );
    if (_vm.error != null && currentEmpty) {
      return CommunityStateView(
        icon: Icons.cloud_off_outlined,
        title: 'Chưa tải được dữ liệu',
        message: _vm.error,
        actionLabel: 'Thử lại',
        onAction: () => _vm.load(),
      );
    }
    return _vm.mine ? _buildMine(notice) : _buildAll(notice);
  }

  Widget _buildMine(Widget? notice) {
    final myPosts = _vm.myPosts;
    if (myPosts.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _vm.load(),
        child: communityEmptyState(
          icon: Icons.article_outlined,
          message: 'Bạn chưa có bài nào',
          hint: 'Tạo bài mới hoặc tham gia một kèo để thấy ở đây.',
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _vm.load(),
      child: ListView.builder(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: myPosts.length + (notice == null ? 0 : 1),
        itemBuilder: (_, index) {
          if (notice != null) {
            if (index == 0) return notice;
            index -= 1;
          }
          final item = myPosts[index];
          return MyPostCard(
            item: item,
            index: index,
            onTap: () => _openPost(item.id),
            onOpenChat: () => _openChat(item),
          );
        },
      ),
    );
  }

  Widget _buildAll(Widget? notice) {
    final posts = _vm.posts;
    if (posts.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _vm.load(),
        child: communityEmptyState(
          icon: Icons.sports_tennis_outlined,
          message: 'Chưa có kèo phù hợp',
          hint: 'Bạn thử đổi từ khóa, trình độ hoặc ngày nhé.',
          notice: notice,
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _vm.load(),
      child: ListView.builder(
        controller: _scroll,
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: posts.length + (notice == null ? 0 : 1) + 1,
        itemBuilder: (_, index) {
          if (notice != null) {
            if (index == 0) return notice;
            index -= 1;
          }
          if (index >= posts.length) {
            return LoadMoreFooter(loading: _vm.loadingMore, hasMore: _vm.hasMore);
          }
          return PlayerPostCard(post: posts[index], index: index, onTap: () => _openPost(posts[index].id));
        },
      ),
    );
  }
}
