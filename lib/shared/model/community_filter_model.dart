/// Kiểu lọc thuần Dart của Cộng đồng (không import Flutter) — ViewModel và widget bộ lọc cùng dùng.

/// Khoảng trình độ 1–8.
typedef LevelRange = ({int min, int max});
const LevelRange kAllCommunityLevels = (min: 1, max: 8);

bool isAllCommunityLevels(LevelRange range) =>
    range.min <= 1 && range.max >= 8;

bool communityLevelOverlaps(int from, int to, LevelRange filter) =>
    from <= filter.max && to >= filter.min;

/// Khu vực đang lọc: tỉnh/thành (null = tất cả) và quận/huyện (chỉ có khi đã chọn tỉnh).
typedef CommunityArea = ({String? province, String? district});
const CommunityArea kNoCommunityArea = (province: null, district: null);
