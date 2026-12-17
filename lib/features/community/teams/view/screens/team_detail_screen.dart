import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/chat/view/screens/community_chat_screen.dart';
import 'package:badminton_app/features/community/teams/model/team_action_model.dart';
import 'package:badminton_app/features/community/teams/view/screens/team_form_screen.dart';
import 'package:badminton_app/features/community/teams/view/widgets/team_detail_sections.dart';
import 'package:badminton_app/features/community/teams/viewmodel/team_detail_viewmodel.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/login_gate.dart';

class TeamDetailScreen extends StatefulWidget {
  final int teamId;
  const TeamDetailScreen({super.key, required this.teamId});

  @override
  State<TeamDetailScreen> createState() => _TeamDetailScreenState();
}

class _TeamDetailScreenState extends State<TeamDetailScreen> {
  late final TeamDetailViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = TeamDetailViewModel(teamId: widget.teamId);
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _toast(String text, {MessageKind kind = MessageKind.danger}) {
    if (mounted) showAppToast(context, text, kind: kind);
  }

  /// Chạy một hành động của ViewModel rồi hiện toast: thành công ([success] nếu có) hoặc lỗi (Thử lại chạy lại hành động).
  Future<void> _run(Future<TeamActionResult> Function(void Function()? onSuccess) action, {String? success}) async {
    final result = await action(success == null ? null : () => _toast(success, kind: MessageKind.success));
    final error = result.error;
    if (error != null && mounted) {
      showApiToast(context, error, onRetry: () => _run(action, success: success));
    }
  }

  Future<void> _confirm(
    String title,
    String message,
    Future<TeamActionResult> Function() action, {
    bool danger = false,
    String confirmLabel = 'Xác nhận',
  }) async {
    final ok = await showConfirmBox(
      context,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: 'Để sau',
      danger: danger,
    );
    if (ok && mounted) _run((_) => action());
  }

  void _openChat() {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CommunityChatScreen(
          roomId: _vm.roomId,
          title: _vm.name,
          kind: 'team',
          contentId: widget.teamId,
        ),
      ),
    ).then((_) => _vm.load());
  }

  void _openEdit() {
    Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (_) => TeamFormScreen(teamId: widget.teamId)),
    ).then((r) {
      if (r == true) _vm.load();
    });
  }

  /// Khách chưa đăng nhập: hiện thông báo "Bạn cần đăng nhập để sử dụng chức năng này".
  /// Đăng nhập xong tải lại trang (tài khoản vừa vào có thể đã là thành viên / đã gửi yêu cầu)
  /// và KHÔNG tự thực hiện thao tác — người dùng tự bấm lại cho chắc.
  Future<void> _promptLogin(String message) async {
    final ok = await LoginGate.ensure(context, message: message);
    if (!ok || !mounted) return;
    await _vm.load();
  }

  Future<void> _join() async {
    if (!_vm.isLoggedIn) {
      await _promptLogin('Đăng nhập để tham gia nhóm và trò chuyện cùng các thành viên.');
      return;
    }
    final result = await _vm.join(
      onSuccess: (pending) => _toast(
        pending ? 'Đã gửi yêu cầu, chờ trưởng nhóm duyệt.' : 'Đã tham gia đội nhóm.',
        kind: MessageKind.success,
      ),
    );
    final error = result.error;
    if (error != null && mounted) showApiToast(context, error, onRetry: _join);
  }

  Future<void> _report() async {
    if (!_vm.isLoggedIn) {
      await _promptLogin('Đăng nhập để báo cáo nội dung vi phạm.');
      return;
    }
    final sent = await reportContent(context, _vm.submitReport);
    if (sent && mounted) _vm.markReported();
  }

  List<Widget> _appBarActions() {
    if (_vm.isLeader) {
      return [
        PopupMenuButton<String>(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onSelected: (v) {
            if (v == 'edit') _openEdit();
            if (v == 'disband') {
              _confirm(
                'Xóa nhóm?',
                'Nhóm sẽ bị giải tán và toàn bộ lịch sử tin nhắn bị xóa vĩnh viễn, không thể khôi phục. Bạn có chắc chắn muốn tiếp tục không?',
                _vm.disband,
                danger: true,
                confirmLabel: 'Đồng ý xóa nhóm',
              );
            }
          },
          itemBuilder: (_) => [
            detailMenuItem('edit', Icons.edit_outlined, 'Sửa nhóm'),
            detailMenuItem('disband', Icons.group_off_outlined, 'Xóa nhóm', danger: true),
          ],
        ),
      ];
    }
    final reported = _vm.reported;
    return [
      IconButton(
        tooltip: reported ? 'Đã báo cáo' : 'Báo cáo',
        onPressed: reported ? null : _report,
        icon: Icon(reported ? Icons.flag : Icons.flag_outlined),
      ),
    ];
  }

  /// Thanh hành động cố định ở đáy: null khi không có nút nào (vd. người đã bị xóa khỏi nhóm).
  Widget? _actionBar() {
    final chatButton = CommunityButton(
      label: 'Vào phòng chat',
      icon: Icons.chat_bubble_outline_rounded,
      onPressed: _openChat,
    );
    if (_vm.isLeader) return chatButton;
    if (_vm.isMember) {
      return Row(
        children: [
          Expanded(
            flex: 4,
            child: CommunityButton(
              label: 'Rời nhóm',
              style: CommunityButtonStyle.dangerOutline,
              busy: _vm.busy,
              onPressed: () => _confirm(
                'Rời đội nhóm?',
                'Bạn sẽ rời khỏi nhóm và phòng chat.',
                _vm.leave,
                danger: true,
                confirmLabel: 'Rời nhóm',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(flex: 6, child: chatButton),
        ],
      );
    }
    if (_vm.requestPending) {
      return CommunityButton(
        label: 'Hủy yêu cầu tham gia',
        style: CommunityButtonStyle.outline,
        busy: _vm.busy,
        onPressed: () => _run((_) => _vm.cancelRequest()),
      );
    }
    if (_vm.myMembershipStatus != 'removed') {
      return CommunityButton(
        label: _vm.approval ? 'Gửi yêu cầu tham gia' : 'Tham gia nhóm',
        icon: Icons.group_add_outlined,
        busy: _vm.busy,
        onPressed: _join,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: _vm, builder: (context, _) => _buildScaffold());
  }

  Widget _buildScaffold() {
    final d = _vm.data;
    if (_vm.loading) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: communityAppBar(title: const Text('Đội nhóm')),
        body: const SkeletonList(count: 3),
      );
    }
    final netKind = _vm.loadNetKind;
    if (d == null && netKind != null) {
      return detailScaffoldNetwork(title: 'Đội nhóm', kind: netKind, onRetry: _vm.retryLoad);
    }
    if (d == null) {
      return detailScaffoldMessage(context, title: 'Đội nhóm', message: _vm.loadError);
    }

    final leader = _vm.isLeader;
    final pending = _vm.pendingRequests;
    final bar = _actionBar();
    return DefaultTabController(
      length: leader ? 3 : 2,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: communityAppBar(title: const Text('Đội nhóm'), actions: _appBarActions()),
        body: Column(
          children: [
            TeamDetailHero(
              data: d,
              name: _vm.name,
              description: _vm.description,
              approval: _vm.approval,
            ),
            TeamDetailTabBar(leader: leader, pendingCount: pending.length),
            Expanded(
              child: TabBarView(
                children: [
                  TeamMembersTab(
                    members: _vm.members,
                    leader: leader,
                    myId: _vm.myId,
                    onRemove: (userId) => _confirm(
                      'Xóa thành viên?',
                      'Người này sẽ không thể tham gia lại nhóm.',
                      () => _vm.removeMember(userId),
                      danger: true,
                      confirmLabel: 'Xóa',
                    ),
                    onTransfer: (userId) => _confirm(
                      'Chuyển quyền trưởng nhóm?',
                      'Bạn sẽ chuyển quyền trưởng nhóm cho thành viên này.',
                      () => _vm.transferLeader(userId),
                      confirmLabel: 'Chuyển quyền',
                    ),
                  ),
                  TeamRulesTab(rules: _vm.rules),
                  if (leader)
                    TeamRequestsTab(
                      pending: pending,
                      busy: _vm.busy,
                      onReject: (requestId) => _run((_) => _vm.rejectRequest(requestId)),
                      onApprove: (requestId) => _run(
                        (onSuccess) => _vm.approveRequest(requestId, onSuccess: onSuccess),
                        success: 'Đã duyệt thành viên.',
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: bar == null ? null : BottomActionBar(child: bar),
      ),
    );
  }
}
