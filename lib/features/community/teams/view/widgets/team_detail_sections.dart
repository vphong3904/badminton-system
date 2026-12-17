import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

// Các khối của màn Chi tiết đội nhóm (tách từ team_detail_screen, R11.2 lượt B). Chỉ nhận dữ liệu + callback.

/// Phần đầu màn: ảnh, tên, khu vực / trình độ / sĩ số / chế độ tham gia, trưởng nhóm + mô tả.
class TeamDetailHero extends StatelessWidget {
  final Map<String, dynamic> data;
  final String name;
  final String description;
  final bool approval;

  const TeamDetailHero({
    super.key,
    required this.data,
    required this.name,
    required this.description,
    required this.approval,
  });

  @override
  Widget build(BuildContext context) {
    final leaderName = textOf(data['tenTruongNhom']);
    return DetailHero(
      leading: Container(
        padding: const EdgeInsets.all(3),
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        child: CommunityAvatar(
          name: name,
          imageUrl: avatarUrlOf(data),
          radius: 30,
          icon: Icons.groups_outlined,
        ),
      ),
      title: name,
      chips: [
        if (textOf(data['khuVuc']).isNotEmpty) HeroChip(Icons.location_on_outlined, textOf(data['khuVuc'])),
        HeroChip(
          Icons.signal_cellular_alt,
          communityLevelRange(intOf(data['trinhDoTu']), intOf(data['trinhDoDen'])),
        ),
        HeroChip(
          Icons.groups_outlined,
          '${intOf(data['soThanhVien'])}/${intOf(data['soThanhVienToiDa'])}',
        ),
        HeroChip(
          approval ? Icons.verified_user_outlined : Icons.login_rounded,
          approval ? 'Cần duyệt' : 'Tham gia tự do',
        ),
      ],
      footer: (description.isEmpty && leaderName.isEmpty)
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leaderName.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(bottom: description.isEmpty ? 0 : 6),
                    child: Row(
                      children: [
                        CommunityAvatar(
                          name: leaderName,
                          imageUrl: avatarUrlOf(data, 'anhTruongNhom'),
                          radius: 13,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Trưởng nhóm: $leaderName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.9)),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (description.isNotEmpty)
                  Text(
                    description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Thanh tab của màn chi tiết: Thành viên · Nội quy · (trưởng nhóm) Yêu cầu duyệt.
class TeamDetailTabBar extends StatelessWidget {
  final bool leader;
  final int pendingCount;

  const TeamDetailTabBar({super.key, required this.leader, required this.pendingCount});

  @override
  Widget build(BuildContext context) {
    return TabBar(
      labelColor: AppTheme.ink,
      unselectedLabelColor: AppTheme.hintGrey,
      indicatorColor: AppTheme.primaryColor,
      indicatorWeight: 3,
      dividerColor: AppTheme.mintLine,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      tabs: [
        const Tab(text: 'Thành viên'),
        const Tab(text: 'Nội quy'),
        if (leader) Tab(text: pendingCount == 0 ? 'Yêu cầu duyệt' : 'Yêu cầu duyệt ($pendingCount)'),
      ],
    );
  }
}

/// Tab Thành viên. Trưởng nhóm có menu xóa thành viên / chuyển quyền trên từng dòng.
class TeamMembersTab extends StatelessWidget {
  final List<Map<String, dynamic>> members;
  final bool leader;
  final int? myId;
  final void Function(int userId) onRemove;
  final void Function(int userId) onTransfer;

  const TeamMembersTab({
    super.key,
    required this.members,
    required this.leader,
    required this.myId,
    required this.onRemove,
    required this.onTransfer,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        CommunityCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: [
              for (final m in members)
                MemberRow(
                  member: m,
                  ownerLabel: 'Trưởng nhóm',
                  isMe: intOf(m['maNguoiDung']) == myId,
                  trailing: leader && textOf(m['vaiTro']) != 'owner'
                      ? PopupMenuButton<String>(
                          icon: const Icon(Icons.more_horiz_rounded, color: AppTheme.hintGrey),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          onSelected: (v) {
                            final memberId = intOf(m['maNguoiDung']);
                            if (v == 'remove') onRemove(memberId);
                            if (v == 'transfer') onTransfer(memberId);
                          },
                          itemBuilder: (_) => [
                            detailMenuItem(
                              'remove',
                              Icons.person_remove_outlined,
                              'Xóa thành viên',
                              danger: true,
                            ),
                            detailMenuItem(
                              'transfer',
                              Icons.swap_horiz_rounded,
                              'Chuyển quyền trưởng nhóm',
                            ),
                          ],
                        )
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tab Nội quy.
class TeamRulesTab extends StatelessWidget {
  final String rules;

  const TeamRulesTab({super.key, required this.rules});

  @override
  Widget build(BuildContext context) {
    if (rules.isEmpty) {
      return const CommunityStateView(
        icon: Icons.gavel_rounded,
        title: 'Nhóm chưa đặt nội quy',
      );
    }
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        CommunityCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  IconTile(icon: Icons.gavel_rounded, size: 32),
                  SizedBox(width: 10),
                  Expanded(child: SectionTitle('Nội quy nhóm')),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                rules,
                style: const TextStyle(fontSize: 14, height: 1.55, color: AppTheme.ink),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tab Yêu cầu duyệt (chỉ trưởng nhóm): từ chối / duyệt từng yêu cầu.
class TeamRequestsTab extends StatelessWidget {
  final List<Map<String, dynamic>> pending;
  final bool busy;
  final void Function(int requestId) onReject;
  final void Function(int requestId) onApprove;

  const TeamRequestsTab({
    super.key,
    required this.pending,
    required this.busy,
    required this.onReject,
    required this.onApprove,
  });

  @override
  Widget build(BuildContext context) {
    if (pending.isEmpty) {
      return const CommunityStateView(
        icon: Icons.mark_email_read_outlined,
        title: 'Không có yêu cầu đang chờ',
        message: 'Khi có người xin vào nhóm, yêu cầu sẽ hiện ở đây.',
      );
    }
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        for (final r in pending)
          CommunityCard(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                CommunityAvatar(name: textOf(r['hoTen']), imageUrl: avatarUrlOf(r), radius: 21),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        textOf(r['hoTen']),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Yêu cầu #${r['maYeuCau']}',
                        style: const TextStyle(fontSize: 12, color: AppTheme.hintGrey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Từ chối',
                  onPressed: busy ? null : () => onReject(intOf(r['maYeuCau'])),
                  style: IconButton.styleFrom(
                    backgroundColor: AppTheme.dangerSoft,
                    foregroundColor: AppTheme.danger,
                  ),
                  icon: const Icon(Icons.close_rounded),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Duyệt',
                  onPressed: busy ? null : () => onApprove(intOf(r['maYeuCau'])),
                  style: IconButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.check_rounded),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
