import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/teams/model/team_model.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

// Thẻ trong danh sách của tab "Đội nhóm": nhóm công khai và nhóm "Của tôi" (tách từ team_groups_tab, R11.2 lượt B).

/// Thẻ một nhóm trong "Khám phá nhóm".
class TeamGroupCard extends StatelessWidget {
  final TeamGroup team;
  final int index;
  final VoidCallback onTap;

  const TeamGroupCard({super.key, required this.team, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final imageUrl = team.avatarUrl;
    final isLeader = team.myRole == 'owner';
    final isMember = team.myRole == 'member';
    return CommunityListCard(
      index: index,
      onTap: onTap,
      leading: CommunityAvatar(
        name: team.name,
        imageUrl: imageUrl,
        radius: 36,
        icon: Icons.groups_outlined,
      ),
      title: team.name,
      metaLines: [
        MetaLine(Icons.place_outlined, team.area.trim().isEmpty ? 'Chưa cập nhật khu vực' : team.area),
      ],
      tags: [
        MiniTag(team.levelText, icon: Icons.bar_chart_rounded),
        MiniTag('${team.memberCount}/${team.maxMembers} thành viên', icon: Icons.groups_2_outlined),
        if (isLeader) const MiniTag('Trưởng nhóm', icon: Icons.workspace_premium_outlined, highlight: true),
        if (isMember) const MiniTag('Thành viên', icon: Icons.person_outline_rounded, highlight: true),
      ],
    );
  }
}

/// Thẻ một nhóm trong "Của tôi": có nút mở phòng chat khi đang là thành viên.
class MyTeamCard extends StatelessWidget {
  final MyTeamItem team;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onChat;

  const MyTeamCard({
    super.key,
    required this.team,
    required this.index,
    required this.onTap,
    required this.onChat,
  });

  @override
  Widget build(BuildContext context) {
    final status = teamStatusInfo(team.status);
    final isLeader = team.role == 'owner';
    final canChat = team.roomId > 0 && team.membershipState == MembershipState.active;
    final avatarUrl = team.avatarUrl;
    return CommunityListCard(
      index: index,
      onTap: onTap,
      leading: CommunityThumb(
        imageUrl: avatarUrl,
        fallback: Container(
          color: AppTheme.mintSoft,
          alignment: Alignment.center,
          child: const Icon(Icons.groups_outlined, size: 30, color: AppTheme.primaryColor),
        ),
      ),
      title: team.name,
      metaLines: [
        MetaLine(Icons.place_outlined, team.area.trim().isEmpty ? 'Chưa cập nhật khu vực' : team.area),
      ],
      tags: [
        MiniTag(status.label, highlight: team.status == 'active'),
        MiniTag(team.levelText, icon: Icons.bar_chart_rounded),
        if (team.maxMembers > 0)
          MiniTag('${team.memberCount}/${team.maxMembers} thành viên', icon: Icons.groups_2_outlined),
        MiniTag(isLeader ? 'Trưởng nhóm' : 'Thành viên',
            icon: isLeader ? Icons.workspace_premium_outlined : Icons.person_outline_rounded,
            highlight: true),
      ],
      trailing: canChat
          ? IconButton(
              tooltip: 'Mở phòng chat',
              onPressed: onChat,
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.mintSoft,
                foregroundColor: AppTheme.primaryColor,
              ),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
            )
          : null,
    );
  }
}
