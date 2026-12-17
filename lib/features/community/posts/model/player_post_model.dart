/// Model Cộng đồng — nhánh Tìm người chơi (G8.8, G13): bài, bài của tôi, đơn/cơ sở/sân để liên kết vào bài.
/// Nguồn field: docs/agent/features/community/api.md + communityService.js.
import 'package:badminton_app/features/community/model/community_common_model.dart';

/// Một thẻ trong danh sách "Tìm người chơi".
class PlayerPost {
  final int id;
  final int ownerId;
  final int roomId;
  final String title;
  final String description;
  final int levelFrom;
  final int levelTo;
  final int slots;
  final DateTime? date;
  final String startTime;
  final String endTime;
  final String area;
  final String cost;
  final int? bookingId;
  final String? coverImage;

  /// URL đầy đủ của ảnh bìa (null nếu chưa có ảnh).
  String? get coverImageUrl => communityFileUrl(coverImage);
  final String status;
  final int memberCount;
  final MembershipState myState;
  final int? facilityId;
  final String facilityName;
  final String courtNames;

  /// Khoảng cách tới cơ sở của bài (km); null khi không có vị trí người dùng.
  final double? distanceKm;

  const PlayerPost({
    required this.id,
    required this.ownerId,
    required this.roomId,
    required this.title,
    required this.description,
    required this.levelFrom,
    required this.levelTo,
    required this.slots,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.area,
    required this.cost,
    required this.bookingId,
    required this.coverImage,
    required this.status,
    required this.memberCount,
    required this.myState,
    this.facilityId,
    this.facilityName = '',
    this.courtNames = '',
    this.distanceKm,
  });

  factory PlayerPost.fromJson(Map<String, dynamic> json) => PlayerPost(
        id: communityInt(json['maBai']),
        ownerId: communityInt(json['maNguoiTao']),
        roomId: communityInt(json['maPhong']),
        title: communityStr(json['tieuDe']),
        description: communityStr(json['moTa']),
        levelFrom: communityInt(json['trinhDoTu'], fallback: 1),
        levelTo: communityInt(json['trinhDoDen'], fallback: 8),
        slots: communityInt(json['soNguoiCan']),
        date: communityDate(json['ngayChoi']),
        startTime: communityHm(json['gioBatDau']),
        endTime: communityHm(json['gioKetThuc']),
        area: communityStr(json['khuVuc']),
        cost: communityStr(json['chiPhi']),
        bookingId: json['maDatSan'] == null ? null : communityInt(json['maDatSan']),
        coverImage: communityNullableStr(json['anhBia']),
        status: communityStr(json['trangThai']),
        memberCount: communityInt(json['soThanhVien']),
        myState: parseMembership(json['trangThaiCuaToi'] ?? json['trangThaiThanhVien']),
        facilityId: json['maCoSo'] == null ? null : communityInt(json['maCoSo']),
        facilityName: communityStr(json['tenCoSo']),
        courtNames: communityStr(json['tenSan']),
        distanceKm: json['khoangCachKm'] == null
            ? null
            : double.tryParse('${json['khoangCachKm']}'),
      );

  String get levelText => communityLevelRange(levelFrom, levelTo);
  int get remainingSlots => (slots - memberCount).clamp(0, slots).toInt();
}

/// Một bài trong mục "Của tôi".
class MyPostItem {
  final int id;
  final String title;
  final String status;
  final DateTime? date;
  final String area;
  final int roomId;
  final String role;
  final MembershipState membershipState;
  final String startTime;
  final String endTime;
  final String facilityName;
  final String courtNames;
  final String? coverImage;

  /// URL đầy đủ của ảnh bìa (null nếu chưa có ảnh).
  String? get coverImageUrl => communityFileUrl(coverImage);
  final int slots;
  final int memberCount;
  final int levelFrom;
  final int levelTo;

  const MyPostItem({
    required this.id,
    required this.title,
    required this.status,
    required this.date,
    required this.area,
    required this.roomId,
    required this.role,
    required this.membershipState,
    this.startTime = '',
    this.endTime = '',
    this.facilityName = '',
    this.courtNames = '',
    this.coverImage,
    this.slots = 0,
    this.memberCount = 0,
    this.levelFrom = 1,
    this.levelTo = 8,
  });

  String get levelText => communityLevelRange(levelFrom, levelTo);

  factory MyPostItem.fromJson(Map<String, dynamic> json) => MyPostItem(
        id: communityInt(json['maBai']),
        title: communityStr(json['tieuDe']),
        status: communityStr(json['trangThai']),
        date: communityDate(json['ngayChoi']),
        area: communityStr(json['khuVuc']),
        roomId: communityInt(json['maPhong']),
        role: communityStr(json['vaiTro']),
        membershipState: parseMembership(json['trangThaiThanhVien']),
        startTime: communityHm(json['gioBatDau']),
        endTime: communityHm(json['gioKetThuc']),
        facilityName: communityStr(json['tenCoSo']),
        courtNames: communityStr(json['tenSan']),
        coverImage: communityNullableStr(json['anhBia']),
        slots: communityInt(json['soNguoiCan']),
        memberCount: communityInt(json['soThanhVien']),
        levelFrom: communityInt(json['trinhDoTu'], fallback: 1),
        levelTo: communityInt(json['trinhDoDen'], fallback: 8),
      );
}

/// Đơn đặt sân đủ điều kiện để liên kết vào bài (đã thanh toán + đã được chủ sân duyệt, chưa qua giờ chơi).
class LinkableBooking {
  final int id;
  final String code;
  final DateTime? date;
  final String startTime;
  final String endTime;
  final int facilityId;
  final String facilityName;
  final String courtNames;
  final String costText;
  final bool alreadyHasPost;

  const LinkableBooking({
    required this.id,
    required this.code,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.facilityId,
    required this.facilityName,
    required this.courtNames,
    required this.costText,
    required this.alreadyHasPost,
  });

  factory LinkableBooking.fromJson(Map<String, dynamic> json) => LinkableBooking(
        id: communityInt(json['maDatSan']),
        code: communityStr(json['maDon']),
        date: communityDate(json['ngayChoi']),
        startTime: communityHm(json['gioBatDau']),
        endTime: communityHm(json['gioKetThuc']),
        facilityId: communityInt(json['maCoSo']),
        facilityName: communityStr(json['tenCoSo']),
        courtNames: communityStr(json['tenSan']),
        costText: communityStr(json['chiPhi']),
        alreadyHasPost: json['daCoBai'] == true,
      );
}

/// Cơ sở chọn được khi đăng bài (chỉ cơ sở đang hoạt động trong hệ thống).
class CommunityFacility {
  final int id;
  final String name;
  final String address;
  final String province;
  final String district;
  final double? distanceKm;

  const CommunityFacility({
    required this.id,
    required this.name,
    required this.address,
    required this.province,
    required this.district,
    this.distanceKm,
  });

  factory CommunityFacility.fromJson(Map<String, dynamic> json) => CommunityFacility(
        id: communityInt(json['maCoSo']),
        name: communityStr(json['tenCoSo']),
        address: communityStr(json['diaChi']),
        province: communityStr(json['tinhThanh']),
        district: communityStr(json['quanHuyen']),
        distanceKm: json['khoangCachKm'] == null
            ? null
            : double.tryParse('${json['khoangCachKm']}'),
      );

  String get areaText => [district, province].where((e) => e.isNotEmpty).join(', ');
}

class CommunityCourt {
  final int id;
  final String name;
  const CommunityCourt({required this.id, required this.name});

  factory CommunityCourt.fromJson(Map<String, dynamic> json) => CommunityCourt(
        id: communityInt(json['maSan']),
        name: communityStr(json['tenSan']),
      );
}
