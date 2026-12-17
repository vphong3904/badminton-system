import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorKind;
import 'package:badminton_app/features/community/chat/view/screens/community_chat_screen.dart';
import 'package:badminton_app/features/community/teams/model/team_model.dart';
import 'package:badminton_app/features/community/teams/view/screens/team_detail_screen.dart';
import 'package:badminton_app/features/community/teams/view/widgets/team_cards.dart';
import 'package:badminton_app/features/community/teams/viewmodel/team_groups_tab_viewmodel.dart';
import 'package:badminton_app/shared/community/community_common.dart';
import 'package:badminton_app/shared/community/community_filter.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/login_gate.dart';
import 'package:badminton_app/shared/model/community_filter_model.dart';
import 'package:badminton_app/shared/network_error.dart';

class TeamGroupsTab extends StatefulWidget {
  final bool active;
  final bool isLoggedIn;
  final Future<bool> Function() requireLogin;

  const TeamGroupsTab({
    super.key,
    required this.active,
    required this.isLoggedIn,
    required this.requireLogin,
  });

  @override
  State<TeamGroupsTab> createState() => _TeamGroupsTabState();
}

class _TeamGroupsTabState extends State<TeamGroupsTab> with AutomaticKeepAliveClientMixin {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scroll = ScrollController();
  late final TeamGroupsTabViewModel _vm;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _vm = TeamGroupsTabViewModel();
    _searchController.addListener(() => _vm.onQueryChanged(_searchController.text));
    _scroll.addListener(_onScroll);
    _vm.syncInputs(active: widget.active, isLoggedIn: widget.isLoggedIn);
  }

  @override
  void didUpdateWidget(covariant TeamGroupsTab oldWidget) {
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
    if (value && !_vm.isLoggedIn) {
      // "Của tôi" cần tài khoản: hiện thông báo yêu cầu đăng nhập, đăng nhập xong mới chuyển sang.
      final ok = await LoginGate.ensure(
        context,
        message: 'Đăng nhập để xem các nhóm bạn đã tạo hoặc tham gia.',
      );
      if (!ok || !mounted) return;
    }
    _vm.setMine(value);
  }

  Future<void> _openTeam(int id) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => TeamDetailScreen(teamId: id)),
    );
    if (mounted) _vm.load(silent: true);
  }

  Future<void> _openChat(MyTeamItem item) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CommunityChatScreen(
          roomId: item.roomId,
          title: item.name,
          kind: 'team',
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
              labels: const ['Khám phá nhóm', 'Của tôi'],
              index: _vm.mine ? 1 : 0,
              onChanged: (value) => _changeMine(value == 1),
            ),
          ),
          if (!_vm.mine)
            CommunitySearchFilterBar(
              controller: _searchController,
              hint: 'Tìm theo tên nhóm hoặc khu vực...',
              onSubmitted: _vm.submitSearch,
              // Bộ trường lọc riêng của tab đội nhóm (không có ngày).
              fields: const [CommunityFilterField.area(), CommunityFilterField.level()],
              values: {'level': _vm.level, 'area': _vm.area},
              onApply: (v) => _vm.applyFilters(
                level: v['level'] as LevelRange,
                area: v['area'] as CommunityArea,
              ),
            ),
          Expanded(
            child: NetworkErrorFrame(
              kind: !_vm.loading ? _vm.netKind : null,
              child: _buildList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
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
    final myTeams = _vm.myTeams;
    if (myTeams.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _vm.load(),
        child: communityEmptyState(
          icon: Icons.diversity_3_outlined,
          message: 'Bạn chưa có đội nhóm nào',
          hint: 'Tạo nhóm mới hoặc tham gia nhóm để thấy ở đây.',
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _vm.load(),
      child: ListView.builder(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: myTeams.length + (notice == null ? 0 : 1),
        itemBuilder: (_, index) {
          if (notice != null) {
            if (index == 0) return notice;
            index -= 1;
          }
          final team = myTeams[index];
          return MyTeamCard(
            team: team,
            index: index,
            onTap: () => _openTeam(team.id),
            onChat: () => _openChat(team),
          );
        },
      ),
    );
  }

  Widget _buildAll(Widget? notice) {
    final teams = _vm.teams;
    if (teams.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _vm.load(),
        child: communityEmptyState(
          icon: Icons.groups_2_outlined,
          message: 'Chưa có đội nhóm phù hợp',
          hint: 'Bạn thử đổi từ khóa hoặc trình độ nhé.',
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
        itemCount: teams.length + (notice == null ? 0 : 1) + 1,
        itemBuilder: (_, index) {
          if (notice != null) {
            if (index == 0) return notice;
            index -= 1;
          }
          if (index >= teams.length) {
            return LoadMoreFooter(loading: _vm.loadingMore, hasMore: _vm.hasMore);
          }
          final team = teams[index];
          return TeamGroupCard(team: team, index: index, onTap: () => _openTeam(team.id));
        },
      ),
    );
  }
}
