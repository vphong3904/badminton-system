import 'dart:async';

import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show ApiException;
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/chat/model/chat_message_model.dart';
import 'package:badminton_app/features/community/chat/view/widgets/chat_connection_banner.dart';
import 'package:badminton_app/features/community/chat/view/widgets/chat_input_bar.dart';
import 'package:badminton_app/features/community/chat/view/widgets/chat_members_sheet.dart';
import 'package:badminton_app/features/community/chat/view/widgets/chat_message_widgets.dart';
import 'package:badminton_app/features/community/chat/viewmodel/chat_viewmodel.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/network_error.dart';

class CommunityChatScreen extends StatefulWidget {
  final int roomId;
  final String title;
  final String kind; // player_post | team
  final int contentId;

  const CommunityChatScreen({
    super.key,
    required this.roomId,
    required this.title,
    required this.kind,
    required this.contentId,
  });

  @override
  State<CommunityChatScreen> createState() => _CommunityChatScreenState();
}

class _CommunityChatScreenState extends State<CommunityChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final ChatViewModel _vm;
  late final StreamSubscription<ChatEvent> _eventSub;
  bool _closing = false; // chỉ đóng màn một lần (tránh pop 2 lần khi ChatClose và _disband trùng nhau)

  @override
  void initState() {
    super.initState();
    _vm = ChatViewModel(roomId: widget.roomId, kind: widget.kind, contentId: widget.contentId);
    _eventSub = _vm.events.listen(_onEvent);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _eventSub.cancel();
    _scroll.removeListener(_onScroll);
    _vm.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Sự kiện từ ViewModel + cuộn
  // ---------------------------------------------------------------------------

  void _onEvent(ChatEvent event) {
    if (!mounted) return;
    switch (event) {
      case ChatToast(:final text, :final kind):
        _toast(
          text,
          kind: switch (kind) {
            ChatToastKind.warning => MessageKind.warning,
            ChatToastKind.success => MessageKind.success,
            ChatToastKind.danger => MessageKind.danger,
          },
        );
      case ChatScroll(:final jump):
        _scrollBottom(jump: jump);
      case ChatClose():
        _close();
    }
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.pop(context);
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels <= 40 && _vm.canLoadOlder) _loadOlder();
    _vm.setShowJump(pos.maxScrollExtent - pos.pixels > 320);
  }

  Future<void> _loadOlder() async {
    final oldMax = _scroll.hasClients ? _scroll.position.maxScrollExtent : 0.0;
    final result = await _vm.loadOlder();
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      _apiError(error, onRetry: _loadOlder);
      return;
    }
    if (!result.started) return;
    // Giữ nguyên vị trí đang đọc sau khi chèn tin cũ lên đầu.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        final delta = _scroll.position.maxScrollExtent - oldMax;
        _scroll.jumpTo(
          (_scroll.position.pixels + delta).clamp(0.0, _scroll.position.maxScrollExtent).toDouble(),
        );
      }
    });
  }

  void _scrollBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (jump) {
        _scroll.jumpTo(max);
        // Độ cao các dòng chỉ chính xác sau khi dựng xong → chốt lại một lần nữa.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      } else {
        _scroll.animateTo(
          max,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Toast + lỗi
  // ---------------------------------------------------------------------------

  void _toast(String text, {MessageKind kind = MessageKind.info}) {
    if (mounted) showAppToast(context, text, kind: kind);
  }

  /// Lỗi của nút hành động (G11.I12): lỗi kết nối → thẻ + banner đỏ đáy; lỗi nghiệp vụ → toast như cũ.
  void _apiError(ApiException e, {VoidCallback? onRetry}) {
    if (!mounted) return;
    if (e.isConnectionError) {
      handleNetworkError(context, e, onRetry: onRetry);
    } else {
      _toast(e.message, kind: MessageKind.danger);
    }
  }

  // ---------------------------------------------------------------------------
  // Gửi tin, thành viên, giải tán
  // ---------------------------------------------------------------------------

  Future<void> _send() async {
    final result = await _vm.send(_input.text, onAccepted: _input.clear);
    if (!mounted) return;
    switch (result.status) {
      case ChatSendStatus.ignored:
      case ChatSendStatus.sent:
        break;
      case ChatSendStatus.invalid:
        _toast(result.message ?? '', kind: MessageKind.warning);
      case ChatSendStatus.apiError:
        _input.text = result.content; // trả lại nội dung để khách gửi lại, không phải gõ lại
        _apiError(result.error!, onRetry: _send);
      case ChatSendStatus.failed:
        _input.text = result.content;
        _toast('Chưa gửi được tin nhắn. Vui lòng thử lại.', kind: MessageKind.danger);
    }
  }

  Future<void> _showMembers() async {
    final result = await _vm.loadMembers();
    if (!mounted) return;
    final error = result.error;
    if (error != null) {
      _apiError(error, onRetry: _showMembers);
      return;
    }
    await showChatMembersSheet(
      context,
      members: result.members,
      myId: _vm.myId,
      isTeam: _vm.isTeam,
      viewerIsOwner: result.viewerIsOwner,
      canDisband: result.canDisband,
      onManage: _manageMember,
      onDisband: _disband,
    );
  }

  Future<void> _manageMember(int uid, bool transfer) async {
    final ok = await showConfirmBox(
      context,
      title: transfer ? 'Chuyển quyền trưởng nhóm' : 'Xóa thành viên',
      message: transfer
          ? 'Bạn sẽ chuyển quyền trưởng nhóm cho thành viên này.'
          : 'Thành viên này sẽ mất quyền truy cập phòng chat.',
      confirmLabel: transfer ? 'Chuyển quyền' : 'Xóa thành viên',
      cancelLabel: 'Để sau',
      danger: !transfer,
    );
    if (!ok || !mounted) return;
    final result = await _vm.manageMember(
      uid,
      transfer: transfer,
      onSuccess: () => _toast(
        transfer ? 'Đã chuyển quyền trưởng nhóm.' : 'Đã xóa thành viên.',
        kind: MessageKind.success,
      ),
    );
    final error = result.error;
    if (error != null) _apiError(error, onRetry: () => _manageMember(uid, transfer));
  }

  /// Chủ phòng giải tán: bấm nút → hộp xác nhận → ViewModel gọi API (nhóm: xóa vĩnh viễn tin nhắn; bài: phòng chỉ xem).
  Future<void> _disband() async {
    if (_vm.disbanding || _vm.removed || !_vm.isOwner) return;
    final isTeam = _vm.isTeam;
    final ok = await showConfirmBox(
      context,
      title: isTeam ? 'Xóa nhóm' : 'Xóa bài',
      message: isTeam
          ? 'Nhóm sẽ bị giải tán và toàn bộ lịch sử tin nhắn bị xóa vĩnh viễn. Bạn có chắc chắn muốn tiếp tục không?'
          : 'Bài sẽ bị xóa và phòng chat chuyển sang chỉ xem. Bạn có chắc chắn muốn xóa bài này không?',
      confirmLabel: isTeam ? 'Xóa nhóm' : 'Xóa bài',
      cancelLabel: 'Để sau',
      danger: true,
    );
    if (!ok || !mounted) return;
    final result = await _vm.disband(
      onSuccess: () => _toast(
        isTeam ? 'Đã giải tán nhóm.' : 'Đã giải tán cuộc trò chuyện.',
        kind: MessageKind.success,
      ),
    );
    if (!mounted) return;
    switch (result.status) {
      case ChatActionStatus.ok:
        _close();
      case ChatActionStatus.apiError:
        _apiError(result.error!, onRetry: _disband);
      case ChatActionStatus.failed:
        _toast('Chưa giải tán được. Vui lòng thử lại.', kind: MessageKind.danger);
      case ChatActionStatus.ignored:
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Giao diện
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: _vm, builder: (context, _) => _buildScaffold());
  }

  Widget _buildScaffold() {
    final isTeam = _vm.isTeam;
    final readOnly = _vm.readOnly;
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: communityAppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isTeam ? Icons.groups_outlined : Icons.sports_tennis_outlined,
                color: Colors.white,
                size: 21,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    readOnly
                        ? 'Chỉ xem · ${_vm.memberCount} thành viên'
                        : '${_vm.memberCount} thành viên',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.88),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_vm.canDisband)
            IconButton(
              tooltip: isTeam ? 'Xóa nhóm' : 'Xóa bài',
              onPressed: _vm.disbanding ? null : _disband,
              icon: _vm.disbanding
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.group_off_outlined),
            ),
          IconButton(
            tooltip: 'Thành viên',
            onPressed: _showMembers,
            icon: const Icon(Icons.people_outline_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          const ChatConnectionBanner(),
          Expanded(
            child: Stack(
              children: [
                _buildMessages(),
                Positioned(
                  right: 14,
                  bottom: 12,
                  child: AnimatedScale(
                    scale: _vm.showJump ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    child: Material(
                      color: Colors.white,
                      elevation: 3,
                      shadowColor: const Color(0x33000000),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _scrollBottom(),
                        child: const SizedBox(
                          width: 42,
                          height: 42,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: AppTheme.primaryColor,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ChatInputBar(
            controller: _input,
            blocked: readOnly || _vm.removed,
            blockedReason: _vm.readOnlyReason,
            sending: _vm.sending,
            onSend: _send,
          ),
        ],
      ),
    );
  }

  Widget _buildMessages() {
    if (_vm.loading) return const Center(child: CircularProgressIndicator());
    final messages = _vm.messages;
    final netKind = _vm.netKind;
    if (netKind != null && messages.isEmpty) {
      return NetworkErrorFrame(
        kind: netKind,
        child: NetworkErrorScroll(kind: netKind, onRefresh: _vm.loadInitial),
      );
    }
    if (_vm.error != null && messages.isEmpty) {
      return CommunityStateView(
        icon: Icons.cloud_off_outlined,
        title: 'Chưa mở được phòng chat',
        message: _vm.error,
        actionLabel: 'Thử lại',
        onAction: _vm.loadInitial,
      );
    }
    if (messages.isEmpty) {
      return const CommunityStateView(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Chưa có tin nhắn nào',
        message: 'Hãy là người gửi lời chào đầu tiên.',
      );
    }
    final rows = _vm.rows;
    final loadingOlder = _vm.loadingOlder;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      itemCount: rows.length + (loadingOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (loadingOlder) {
          if (index == 0) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          index -= 1;
        }
        final row = rows[index];
        final day = row.day;
        if (day != null) return ChatDaySeparator(day: day);
        return ChatMessageRow(row: row, myId: _vm.myId, animateAfterId: _vm.animateAfterId);
      },
    );
  }
}
