import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/chat/view/screens/community_chat_screen.dart';
import 'package:badminton_app/features/community/posts/model/player_post_action_model.dart';
import 'package:badminton_app/features/community/posts/view/screens/player_post_form_screen.dart';
import 'package:badminton_app/features/community/posts/view/widgets/post_detail_sections.dart';
import 'package:badminton_app/features/community/posts/viewmodel/player_post_detail_viewmodel.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

class PlayerPostDetailScreen extends StatefulWidget {
  final int postId;
  const PlayerPostDetailScreen({super.key, required this.postId});

  @override
  State<PlayerPostDetailScreen> createState() => _PlayerPostDetailScreenState();
}

class _PlayerPostDetailScreenState extends State<PlayerPostDetailScreen> {
  late final PlayerPostDetailViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = PlayerPostDetailViewModel(postId: widget.postId);
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  /// Chạy một hành động của ViewModel rồi hiện toast: thành công ([success] nếu có) hoặc lỗi (Thử lại chạy lại hành động).
  Future<void> _run(Future<PostActionResult> Function(void Function()? onSuccess) action, {String? success}) async {
    final result = await action(success == null
        ? null
        : () {
            if (mounted) showAppToast(context, success, kind: MessageKind.success);
          });
    final error = result.error;
    if (error != null && mounted) {
      showApiToast(context, error, onRetry: () => _run(action, success: success));
    }
  }

  Future<void> _confirm(
    String title,
    String message,
    Future<PostActionResult> Function() action, {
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
          title: _vm.title,
          kind: 'player_post',
          contentId: widget.postId,
        ),
      ),
    ).then((_) => _vm.load());
  }

  void _openEdit() {
    Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (_) => PlayerPostFormScreen(postId: widget.postId)),
    ).then((r) {
      if (r == true) _vm.load();
    });
  }

  List<Widget> _appBarActions() {
    if (_vm.isOwner) {
      final status = _vm.status;
      return [
        PopupMenuButton<String>(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onSelected: (v) {
            if (v == 'edit') _openEdit();
            if (v == 'close') {
              _confirm(
                'Đóng tuyển?',
                'Người khác sẽ không thể tham gia bài này nữa.',
                _vm.closeRecruiting,
                confirmLabel: 'Đóng tuyển',
              );
            }
            if (v == 'open') _run((_) => _vm.reopen());
            if (v == 'cancel') {
              _confirm(
                'Xóa bài',
                'Bài sẽ bị xóa và phòng chat chuyển sang chỉ xem. Bạn có chắc chắn muốn xóa bài này không?',
                _vm.cancelPost,
                danger: true,
                confirmLabel: 'Xóa bài',
              );
            }
          },
          itemBuilder: (_) => [
            detailMenuItem('edit', Icons.edit_outlined, 'Sửa bài'),
            if (status == 'open' || status == 'full')
              detailMenuItem('close', Icons.lock_outline_rounded, 'Đóng tuyển'),
            if (status == 'closed') detailMenuItem('open', Icons.lock_open_rounded, 'Mở tuyển'),
            if (status != 'cancelled')
              detailMenuItem('cancel', Icons.cancel_outlined, 'Xóa bài', danger: true),
          ],
        ),
      ];
    }
    final reported = _vm.reported;
    return [
      IconButton(
        tooltip: reported ? 'Đã báo cáo' : 'Báo cáo',
        onPressed: reported
            ? null
            : () async {
                final sent = await reportContent(context, _vm.submitReport);
                if (sent && mounted) _vm.markReported();
              },
        icon: Icon(reported ? Icons.flag : Icons.flag_outlined),
      ),
    ];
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
        appBar: communityAppBar(title: const Text('Bài tìm đồng đội')),
        body: const SkeletonList(count: 3),
      );
    }
    final netKind = _vm.loadNetKind;
    if (d == null && netKind != null) {
      return detailScaffoldNetwork(title: 'Bài tìm đồng đội', kind: netKind, onRetry: _vm.retryLoad);
    }
    if (d == null) {
      return detailScaffoldMessage(context, title: 'Bài tìm đồng đội', message: _vm.loadError);
    }

    final description = _vm.description;
    final hostName = _vm.hostName;
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: communityAppBar(
        title: const Text('Bài tìm đồng đội'),
        actions: _appBarActions(),
      ),
      body: RefreshIndicator(
        onRefresh: _vm.load,
        child: ListView(
          primary: false,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            PostDetailHero(data: d, host: _vm.host, hostName: hostName),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_vm.isRemoved) const PostRemovedNotice(),
                  PostInfoCard(data: d, hostName: hostName),
                  const SizedBox(height: 12),
                  PostCapacityCard(data: d),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    PostDescriptionCard(description: description),
                  ],
                  const SizedBox(height: 12),
                  PostMembersCard(
                    members: _vm.members,
                    myId: _vm.myId,
                    isOwner: _vm.isOwner,
                    onRemoveMember: (userId) => _confirm(
                      'Xóa thành viên?',
                      'Người này sẽ không thể tham gia lại bài.',
                      () => _vm.removeMember(userId),
                      danger: true,
                      confirmLabel: 'Xóa',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _vm.isRemoved
          ? null
          : PostDetailActionBar(
              isOwner: _vm.isOwner,
              isMember: _vm.isMember,
              status: _vm.status,
              busy: _vm.busy,
              onChat: _openChat,
              onLeave: () => _confirm(
                'Rời bài?',
                'Bạn sẽ rời khỏi nhóm chat của bài này.',
                _vm.leave,
                danger: true,
                confirmLabel: 'Rời bài',
              ),
              onJoin: () => _run(
                (onSuccess) => _vm.join(onSuccess: onSuccess),
                success: 'Đã đăng ký tham gia bài.',
              ),
            ),
    );
  }
}
