import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

// Các khối của màn Chi tiết bài tìm đồng đội (tách từ player_post_detail_screen, R11.2). Chỉ nhận dữ liệu + callback.

/// Phần đầu màn: tên bài, trạng thái, ngày giờ, người đăng.
class PostDetailHero extends StatelessWidget {
  final Map<String, dynamic> data;
  final Map<String, dynamic>? host;
  final String hostName;

  const PostDetailHero({super.key, required this.data, required this.host, required this.hostName});

  @override
  Widget build(BuildContext context) {
    final info = postStatusInfo(textOf(data['trangThai']));
    return DetailHero(
      title: textOf(data['tieuDe']),
      chips: [
        StatusPill(info.label, tone: info.tone),
        HeroChip(Icons.calendar_today_outlined, dateText(data['ngayChoi'])),
        HeroChip(
          Icons.schedule_rounded,
          '${timeText(data['gioBatDau'])} – ${timeText(data['gioKetThuc'])}',
        ),
      ],
      footer: hostName.isEmpty
          ? null
          : Row(
              children: [
                CommunityAvatar(
                  name: hostName,
                  imageUrl: host == null ? null : avatarUrlOf(host!),
                  radius: 13,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Đăng bởi $hostName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Dải báo "Nội dung đã bị gỡ." khi bài bị ẩn/gỡ.
class PostRemovedNotice extends StatelessWidget {
  const PostRemovedNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.dangerSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        children: [
          Icon(Icons.error_outline_rounded, color: AppTheme.danger),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Nội dung đã bị gỡ.',
              style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thẻ thông tin: thời gian, người đăng, khu vực, sân/địa chỉ, trình độ, hạn tuyển, chi phí, đơn liên kết.
class PostInfoCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final String hostName;

  const PostInfoCard({super.key, required this.data, required this.hostName});

  @override
  Widget build(BuildContext context) {
    final d = data;
    return CommunityCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 2),
      child: Column(
        children: [
          InfoTileRow(
            icon: Icons.calendar_month_outlined,
            label: 'Thời gian',
            value: '${dateText(d['ngayChoi'])} · ${timeText(d['gioBatDau'])}–${timeText(d['gioKetThuc'])}',
          ),
          if (hostName.isNotEmpty)
            InfoTileRow(icon: Icons.person_outline_rounded, label: 'Người đăng', value: hostName),
          if (textOf(d['khuVuc']).isNotEmpty)
            InfoTileRow(icon: Icons.location_on_outlined, label: 'Khu vực', value: textOf(d['khuVuc'])),
          if (textOf(d['tenCoSo']).isNotEmpty)
            InfoTileRow(
              icon: Icons.stadium_outlined,
              label: 'Sân / địa chỉ',
              value: [
                [textOf(d['tenCoSo']), textOf(d['tenSan'])].where((e) => e.isNotEmpty).join(' · '),
                textOf(d['diaChiCoSo']),
              ].where((e) => e.isNotEmpty).join('\n'),
            ),
          InfoTileRow(
            icon: Icons.signal_cellular_alt,
            label: 'Trình độ',
            value: communityLevelRange(intOf(d['trinhDoTu']), intOf(d['trinhDoDen'])),
          ),
          if (dateTimeText(d['hanTuyen']).isNotEmpty)
            InfoTileRow(icon: Icons.timer_outlined, label: 'Hạn tuyển', value: dateTimeText(d['hanTuyen'])),
          if (textOf(d['chiPhi']).isNotEmpty)
            InfoTileRow(icon: Icons.payments_outlined, label: 'Chi phí', value: textOf(d['chiPhi'])),
          if (d['maDatSan'] != null)
            InfoTileRow(
              icon: Icons.confirmation_number_outlined,
              label: 'Đơn đặt sân đã liên kết',
              value: '#${d['maDatSan']} · ${textOf(d['tenCoSo'])} · ${textOf(d['tenSan'])}',
            ),
        ],
      ),
    );
  }
}

/// Thẻ "Số người tham gia" (thanh tiến độ + số chỗ còn lại).
class PostCapacityCard extends StatelessWidget {
  final Map<String, dynamic> data;

  const PostCapacityCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final d = data;
    return CommunityCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Số người tham gia'),
          const SizedBox(height: 12),
          CapacityBar(current: intOf(d['soThanhVien']), total: intOf(d['soNguoiCan'])),
          if (d['soChoConLai'] != null) ...[
            const SizedBox(height: 8),
            Text(
              'Còn ${intOf(d['soChoConLai'])} chỗ trống',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.hintGrey, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}

class PostDescriptionCard extends StatelessWidget {
  final String description;

  const PostDescriptionCard({super.key, required this.description});

  @override
  Widget build(BuildContext context) {
    return CommunityCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Mô tả & ghi chú'),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(fontSize: 14, height: 1.5, color: AppTheme.ink)),
        ],
      ),
    );
  }
}

/// Danh sách thành viên; chủ bài có nút xóa thành viên ([onRemoveMember] nhận mã người dùng).
class PostMembersCard extends StatelessWidget {
  final List<Map<String, dynamic>> members;
  final int? myId;
  final bool isOwner;
  final void Function(int userId) onRemoveMember;

  const PostMembersCard({
    super.key,
    required this.members,
    required this.myId,
    required this.isOwner,
    required this.onRemoveMember,
  });

  @override
  Widget build(BuildContext context) {
    return CommunityCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            'Thành viên',
            trailing: MiniTag('${members.length}', icon: Icons.people_outline_rounded, highlight: true),
          ),
          const SizedBox(height: 6),
          for (final m in members)
            MemberRow(
              member: m,
              ownerLabel: 'Chủ bài',
              isMe: intOf(m['maNguoiDung']) == myId,
              trailing: isOwner && textOf(m['vaiTro']) != 'owner'
                  ? IconButton(
                      tooltip: 'Xóa thành viên',
                      icon: const Icon(Icons.person_remove_outlined, color: AppTheme.danger),
                      onPressed: () => onRemoveMember(intOf(m['maNguoiDung'])),
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}

/// Thanh hành động cố định ở đáy: chủ bài → vào chat; thành viên → rời + vào chat; người ngoài → đăng ký.
class PostDetailActionBar extends StatelessWidget {
  final bool isOwner;
  final bool isMember;
  final String status;
  final bool busy;
  final VoidCallback onChat;
  final VoidCallback onLeave;
  final VoidCallback onJoin;

  const PostDetailActionBar({
    super.key,
    required this.isOwner,
    required this.isMember,
    required this.status,
    required this.busy,
    required this.onChat,
    required this.onLeave,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    final chatButton = CommunityButton(
      label: 'Vào phòng chat',
      icon: Icons.chat_bubble_outline_rounded,
      onPressed: onChat,
    );
    final Widget bar;
    if (isOwner) {
      bar = chatButton;
    } else if (isMember) {
      bar = Row(
        children: [
          Expanded(
            flex: 4,
            child: CommunityButton(
              label: 'Rời bài',
              style: CommunityButtonStyle.dangerOutline,
              busy: busy,
              onPressed: onLeave,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(flex: 6, child: chatButton),
        ],
      );
    } else {
      final canJoin = status == 'open';
      bar = CommunityButton(
        label: switch (status) {
          'full' => 'Đã đủ người',
          'closed' => 'Đã đóng tuyển',
          'ended' => 'Bài đã kết thúc',
          'cancelled' => 'Bài đã hủy',
          _ => 'Đăng ký tham gia',
        },
        icon: canJoin ? Icons.how_to_reg_outlined : null,
        busy: busy,
        onPressed: canJoin ? onJoin : null,
      );
    }
    return BottomActionBar(child: bar);
  }
}
