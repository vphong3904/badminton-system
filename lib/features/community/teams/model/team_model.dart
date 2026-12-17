/// Model Cộng đồng — nhánh Đội nhóm (G8.9): thẻ đội nhóm và đội nhóm của tôi.
/// Nguồn field: docs/agent/features/community/api.md + communityService.js.
import 'package:badminton_app/features/community/model/community_common_model.dart';

/// Một thẻ trong danh sách đội nhóm.
class TeamGroup {
  final int id;
  final int leaderId;
  final int roomId;
  final String name;
  final String? avatar;

  /// URL đầy đủ của ảnh đại diện (null nếu chưa có ảnh).
  String? get avatarUrl => communityFileUrl(avatar);
  final String description;
  final String area;
  final int levelFrom;
  final int levelTo;
  final int maxMembers;
  final String joinMode;
  final String status;
  final int memberCount;
  final MembershipState myState;

  /// Vai trò của tôi trong nhóm: 'owner' (trưởng nhóm), 'member', hoặc rỗng nếu chưa tham gia.
  final String myRole;

  const TeamGroup({
    required this.id,
    required this.leaderId,
    required this.roomId,
    required this.name,
    required this.avatar,
    required this.description,
    required this.area,
    required this.levelFrom,
    required this.levelTo,
    required this.maxMembers,
    required this.joinMode,
    required this.status,
    required this.memberCount,
    required this.myState,
    this.myRole = '',
  });

  factory TeamGroup.fromJson(Map<String, dynamic> json) => TeamGroup(
        id: communityInt(json['maDoi']),
        leaderId: communityInt(json['maTruongNhom']),
        roomId: communityInt(json['maPhong']),
        name: communityStr(json['tenNhom']),
        avatar: communityNullableStr(json['anhDaiDien']),
        description: communityStr(json['moTa']),
        area: communityStr(json['khuVuc']),
        levelFrom: communityInt(json['trinhDoTu'], fallback: 1),
        levelTo: communityInt(json['trinhDoDen'], fallback: 8),
        maxMembers: communityInt(json['soThanhVienToiDa']),
        joinMode: communityStr(json['cheDoThamGia']),
        status: communityStr(json['trangThai']),
        memberCount: communityInt(json['soThanhVien']),
        myState: parseMembership(json['trangThaiCuaToi'] ?? json['trangThaiThanhVien']),
        myRole: communityStr(json['vaiTroCuaToi']),
      );

  String get levelText => communityLevelRange(levelFrom, levelTo);
  int get remainingSlots => (maxMembers - memberCount).clamp(0, maxMembers).toInt();
  String get joinModeLabel => joinMode == 'approval' ? 'Cần duyệt' : 'Tham gia tự do';
}

/// Một nhóm trong mục "Của tôi".
class MyTeamItem {
  final int id;
  final String name;
  final String status;
  final int roomId;
  final String role;
  final MembershipState membershipState;
  final String? avatar;

  /// URL đầy đủ của ảnh đại diện (null nếu chưa có ảnh).
  String? get avatarUrl => communityFileUrl(avatar);
  final String area;
  final int levelFrom;
  final int levelTo;
  final int maxMembers;
  final int memberCount;

  const MyTeamItem({
    required this.id,
    required this.name,
    required this.status,
    required this.roomId,
    required this.role,
    required this.membershipState,
    this.avatar,
    this.area = '',
    this.levelFrom = 1,
    this.levelTo = 8,
    this.maxMembers = 0,
    this.memberCount = 0,
  });

  String get levelText => communityLevelRange(levelFrom, levelTo);

  factory MyTeamItem.fromJson(Map<String, dynamic> json) => MyTeamItem(
        id: communityInt(json['maDoi']),
        name: communityStr(json['tenNhom']),
        status: communityStr(json['trangThai']),
        roomId: communityInt(json['maPhong']),
        role: communityStr(json['vaiTro']),
        membershipState: parseMembership(json['trangThaiThanhVien']),
        avatar: communityNullableStr(json['anhDaiDien']),
        area: communityStr(json['khuVuc']),
        levelFrom: communityInt(json['trinhDoTu'], fallback: 1),
        levelTo: communityInt(json['trinhDoDen'], fallback: 8),
        maxMembers: communityInt(json['soThanhVienToiDa']),
        memberCount: communityInt(json['soThanhVien']),
      );
}
