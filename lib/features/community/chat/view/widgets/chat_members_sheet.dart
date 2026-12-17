import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

/// Hộp "Thành viên phòng" của màn chat (tách từ community_chat_screen, R11.3). Chỉ nhận dữ liệu + callback:
/// [onManage] (xóa thành viên / chuyển quyền) và [onDisband] do màn chat xử lý (hộp xác nhận, gọi ViewModel).
Future<void> showChatMembersSheet(
  BuildContext context, {
  required List<Map<String, dynamic>> members,
  required int? myId,
  required bool isTeam,
  required bool viewerIsOwner,
  required bool canDisband,
  required void Function(int userId, bool transfer) onManage,
  required VoidCallback onDisband,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.fieldBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Thành viên phòng',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  MiniTag('${members.length} người', icon: Icons.people_outline, highlight: true),
                ],
              ),
              const SizedBox(height: 6),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: members.length,
                  itemBuilder: (context, index) => _memberTile(
                    sheetContext,
                    members[index],
                    viewerIsOwner,
                    myId: myId,
                    isTeam: isTeam,
                    onManage: onManage,
                  ),
                ),
              ),
              if (canDisband) ...[
                const SizedBox(height: 12),
                CommunityButton(
                  label: isTeam ? 'Xóa nhóm' : 'Xóa bài',
                  icon: Icons.group_off_outlined,
                  style: CommunityButtonStyle.dangerOutline,
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    onDisband();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _memberTile(
  BuildContext sheetContext,
  Map<String, dynamic> m,
  bool viewerIsOwner, {
  required int? myId,
  required bool isTeam,
  required void Function(int userId, bool transfer) onManage,
}) {
  final uid = communityInt(m['maNguoiDung']);
  final role = communityStr(m['vaiTro']);
  final name = communityStr(m['hoTen']);
  final isMe = uid == myId;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        CommunityAvatar(
          name: name,
          imageUrl: avatarUrlOf(m),
          radius: 21,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 6),
                    const MiniTag('Bạn', highlight: true),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  if (role == 'owner')
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(
                        Icons.workspace_premium_rounded,
                        size: 14,
                        color: AppTheme.warning,
                      ),
                    ),
                  Text(
                    role == 'owner'
                        ? (isTeam ? 'Trưởng nhóm' : 'Chủ phòng')
                        : 'Thành viên',
                    style: const TextStyle(fontSize: 12, color: AppTheme.hintGrey),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (viewerIsOwner && !isMe)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz_rounded, color: AppTheme.hintGrey),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            onSelected: (v) {
              Navigator.pop(sheetContext);
              if (v == 'remove') onManage(uid, false);
              if (v == 'transfer') onManage(uid, true);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'remove',
                child: Row(
                  children: [
                    Icon(Icons.person_remove_outlined, size: 18, color: AppTheme.danger),
                    SizedBox(width: 10),
                    Text('Xóa thành viên'),
                  ],
                ),
              ),
              if (isTeam)
                const PopupMenuItem(
                  value: 'transfer',
                  child: Row(
                    children: [
                      Icon(Icons.swap_horiz_rounded, size: 18, color: AppTheme.primaryColor),
                      SizedBox(width: 10),
                      Text('Chuyển quyền trưởng nhóm'),
                    ],
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}
