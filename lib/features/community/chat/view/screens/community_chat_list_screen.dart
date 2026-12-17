import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show NetworkErrorKind;
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/chat/view/screens/community_chat_screen.dart';
import 'package:badminton_app/features/community/chat/view/widgets/chat_room_card.dart';
import 'package:badminton_app/features/community/chat/viewmodel/chat_list_viewmodel.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/network_error.dart';

class CommunityChatListScreen extends StatefulWidget {
  const CommunityChatListScreen({super.key});

  @override
  State<CommunityChatListScreen> createState() => _CommunityChatListScreenState();
}

class _CommunityChatListScreenState extends State<CommunityChatListScreen> {
  late final ChatListViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = ChatListViewModel();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _openRoom(Map<String, dynamic> room) async {
    final kind = communityStr(room['loaiNoiDung']).isEmpty ? 'player_post' : communityStr(room['loaiNoiDung']);
    final title = communityStr(room['tieuDe']).isEmpty ? 'Cuộc trò chuyện' : communityStr(room['tieuDe']);
    final roomId = communityInt(room['maPhong']);
    _vm.openRoom(room); // mở phòng thì badge về 0 ngay
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CommunityChatScreen(
          roomId: roomId,
          title: title,
          kind: kind,
          contentId: communityInt(room['maNoiDung']),
        ),
      ),
    );
    if (mounted) _vm.closeRoom();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: communityAppBar(title: const Text('Trò chuyện')),
        body: NetworkErrorFrame(
          kind: _vm.loading && _vm.rooms.isEmpty ? null : _vm.netKind,
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final rooms = _vm.rooms;
    if (_vm.loading && rooms.isEmpty) return const SkeletonList(count: 6);
    final netKind = _vm.netKind;
    if (netKind != null && rooms.isEmpty) {
      return NetworkErrorScroll(kind: netKind, onRefresh: _vm.load);
    }
    // Có danh sách mà tải lại lỗi: thẻ lỗi nằm đầu danh sách (Thử lại chỉ với lỗi máy chủ, Q15).
    final notice = netKind == null
        ? null
        : NetworkErrorNotice(
            kind: netKind,
            showRetry: netKind == NetworkErrorKind.server,
            onRetry: _vm.load,
          );
    if (_vm.error != null && rooms.isEmpty) {
      return CommunityStateView(
        icon: Icons.cloud_off_outlined,
        title: 'Chưa tải được trò chuyện',
        message: _vm.error,
        actionLabel: 'Thử lại',
        onAction: _vm.load,
      );
    }
    if (rooms.isEmpty) {
      return RefreshIndicator(
        onRefresh: _vm.load,
        child: ListView(
          primary: false,
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 90),
            CommunityStateView(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'Chưa có cuộc trò chuyện nào',
              message: 'Tham gia một kèo hoặc đội nhóm để bắt đầu trò chuyện.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _vm.load,
      child: ListView.builder(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: rooms.length + (notice == null ? 0 : 1),
        itemBuilder: (context, index) {
          if (notice != null) {
            if (index == 0) return notice;
            index -= 1;
          }
          final room = rooms[index];
          return ChatRoomCard(room: room, index: index, onTap: () => _openRoom(room));
        },
      ),
    );
  }
}
