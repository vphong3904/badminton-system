import 'package:badminton_app/core/network/api_client.dart' show ApiException;
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/data/community_json.dart' show communityYmd;
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/posts/data/player_posts_repository.dart';
import 'package:badminton_app/features/community/posts/model/player_post_action_model.dart';
import 'package:badminton_app/features/community/posts/model/player_post_model.dart';

/// State + logic của form Tạo / Sửa bài tìm đồng đội: tải bài để sửa, liên kết đơn đặt sân (khóa ngày giờ / cơ sở /
/// sân / chi phí theo đơn), chọn cơ sở + sân, ngày giờ, trình độ, kiểm đầu vào rồi gửi. Các ô chữ (tiêu đề, mô tả,
/// chi phí, số người) và ảnh bìa do View giữ (`TextEditingController`, `CoverImageController`); View truyền chữ vào
/// [save] và nhận giá trị ban đầu từ [load]. Không giữ context: toast / điều hướng do View làm theo kết quả.
class PlayerPostFormViewModel extends SafeChangeNotifier {
  PlayerPostFormViewModel({this.postId, PlayerPostsRepository? repository})
      : _repo = repository ?? const PlayerPostsRepository(),
        _loading = postId != null;

  /// Chi phí để trống thì server ghi chữ này; ô nhập giữ trống để không lưu thành chi phí giả.
  static const String noCostText = 'Tạm thời chưa có chi phí cụ thể';

  final int? postId;
  final PlayerPostsRepository _repo;

  bool get editing => postId != null;

  // Đơn đặt sân (nếu có) + cơ sở (chọn trong CSDL) + sân.
  List<LinkableBooking> _bookings = const [];
  bool _bookingsLoaded = false;
  bool _bookingsLoading = false;
  LinkableBooking? _linked; // đơn vừa chọn trong lần mở form này
  bool _orderLocked = false; // bài đã/đang liên kết đơn: ngày giờ, cơ sở, sân, chi phí lấy theo đơn
  String _lockedCode = '';
  String _lockedCost = '';
  int? _facilityId;
  String _facilityName = '';
  String _facilityArea = '';
  String _courtText = '';
  List<CommunityCourt> _courts = const [];
  final Set<int> _courtIds = <int>{};
  bool _courtsLoading = false;
  DateTime _date = _tomorrow();
  PostClock _start = (hour: 18, minute: 0);
  PostClock _end = (hour: 20, minute: 0);
  int _min = 1;
  int _max = 8;
  bool _loading;
  bool _saving = false;

  List<LinkableBooking> get bookings => _bookings;
  bool get bookingsLoaded => _bookingsLoaded;
  bool get bookingsLoading => _bookingsLoading;
  LinkableBooking? get linked => _linked;
  bool get orderLocked => _orderLocked;
  String get lockedCode => _lockedCode;
  String get lockedCost => _lockedCost;
  int? get facilityId => _facilityId;
  String get facilityName => _facilityName;
  String get facilityArea => _facilityArea;
  String get courtText => _courtText;
  List<CommunityCourt> get courts => _courts;
  bool get courtsLoading => _courtsLoading;
  bool isCourtSelected(int id) => _courtIds.contains(id);
  DateTime get date => _date;
  PostClock get start => _start;
  PostClock get end => _end;
  int get levelMin => _min;
  int get levelMax => _max;
  bool get loading => _loading;
  bool get saving => _saving;

  /// Ngày chơi dạng `yyyy-MM-dd` (View đưa cho `dateText`).
  String get dateYmd => communityYmd(_date);

  static DateTime _tomorrow() {
    final t = DateTime.now().add(const Duration(days: 1));
    return DateTime(t.year, t.month, t.day);
  }

  PostClock _parseClock(dynamic value, PostClock fallback) {
    final text = communityStr(value);
    if (text.length < 5) return fallback;
    return (
      hour: int.tryParse(text.substring(0, 2)) ?? fallback.hour,
      minute: int.tryParse(text.substring(3, 5)) ?? fallback.minute,
    );
  }

  // TẢI BÀI ĐỂ SỬA

  /// Mở sửa bài: tải chi tiết, nạp state, trả giá trị ô nhập cho View đổ vào controller. Không sửa bài thì trả
  /// kết quả rỗng. Danh sách sân của cơ sở được tải nền sau đó ([PostFormLoadResult.courtsLoad]).
  Future<PostFormLoadResult> load() async {
    final id = postId;
    if (id == null) return const PostFormLoadResult();
    _loading = true;
    safeNotify();
    PlayerPostFormValues? values;
    ApiException? error;
    try {
      final d = await _repo.fetchPost(id);
      _facilityId = d['maCoSo'] == null ? null : communityInt(d['maCoSo']);
      _facilityName = communityStr(d['tenCoSo']);
      _facilityArea = communityStr(d['khuVuc']);
      _courtText = communityStr(d['tenSan']);
      _orderLocked = d['maDatSan'] != null;
      _lockedCode = _orderLocked ? 'Đơn #${communityStr(d['maDatSan'])}' : '';
      _lockedCost = communityStr(d['chiPhi']);
      _min = communityInt(d['trinhDoTu']).clamp(1, 8).toInt();
      _max = communityInt(d['trinhDoDen']).clamp(1, 8).toInt();
      final dateText = communityStr(d['ngayChoi']);
      _date = DateTime.tryParse(dateText.length >= 10 ? dateText.substring(0, 10) : '') ?? _date;
      _start = _parseClock(d['gioBatDau'], _start);
      _end = _parseClock(d['gioKetThuc'], _end);
      values = PlayerPostFormValues(
        title: communityStr(d['tieuDe']),
        description: communityStr(d['moTa']),
        // Chi phí tự ghi "Tạm thời chưa có chi phí cụ thể" thì để trống ô nhập.
        cost: (_orderLocked || _lockedCost == noCostText) ? '' : _lockedCost,
        slots: '${d['soNguoiCan'] ?? 4}',
        coverRemote: communityStr(d['anhBia']),
      );
    } on ApiException catch (e) {
      error = e;
    }
    if (isDisposed) return PostFormLoadResult(values: values, error: error);
    _loading = false;
    safeNotify();
    final courtsLoad = _facilityId != null && !_orderLocked ? loadCourts(keepText: true) : null;
    return PostFormLoadResult(values: values, error: error, courtsLoad: courtsLoad);
  }

  // ĐƠN ĐẶT SÂN

  /// Tải danh sách đơn đủ điều kiện liên kết (một lần). Trả lỗi nếu có để View báo.
  Future<ApiException?> loadBookings() async {
    if (_bookingsLoading) return null;
    _bookingsLoading = true;
    safeNotify();
    ApiException? error;
    try {
      _bookings = await _repo.fetchLinkableBookings();
      _bookingsLoaded = true;
    } on ApiException catch (e) {
      error = e;
    }
    _bookingsLoading = false;
    safeNotify();
    return error;
  }

  /// Chọn đơn: tự trích ngày, giờ bắt đầu/kết thúc, cơ sở, tên sân, chi phí; các trường này bị khóa.
  void linkBooking(LinkableBooking picked) {
    _linked = picked;
    _orderLocked = true;
    _lockedCode = 'Mã đơn ${picked.code}';
    _lockedCost = picked.costText;
    _facilityId = picked.facilityId;
    _facilityName = picked.facilityName;
    _courtText = picked.courtNames;
    _courts = const [];
    _courtIds.clear();
    _date = picked.date ?? _date;
    _start = _parseClock(picked.startTime, _start);
    _end = _parseClock(picked.endTime, _end);
    safeNotify();
  }

  /// Bỏ chọn đơn: cơ sở giữ nguyên, tải lại danh sách sân để chọn sân. View tự xóa ô chi phí.
  Future<ApiException?> unlinkBooking() {
    _linked = null;
    _orderLocked = false;
    _lockedCode = '';
    _lockedCost = '';
    safeNotify();
    return _facilityId != null ? loadCourts(keepText: true) : Future<ApiException?>.value(null);
  }

  // CƠ SỞ + SÂN

  /// Chọn cơ sở; đổi sang cơ sở khác thì xóa sân đã chọn rồi tải sân của cơ sở mới.
  /// Tìm cơ sở cho bảng chọn cơ sở (View chỉ truyền hàm này cho `showFacilityPickerSheet`).
  Future<List<CommunityFacility>> searchFacilities({String? query, double? latitude, double? longitude}) =>
      _repo.searchFacilities(query: query, latitude: latitude, longitude: longitude);

  Future<ApiException?> selectFacility(CommunityFacility facility) {
    final changed = facility.id != _facilityId;
    _facilityId = facility.id;
    _facilityName = facility.name;
    _facilityArea = facility.areaText;
    if (changed) {
      _courts = const [];
      _courtIds.clear();
      _courtText = '';
    }
    safeNotify();
    return changed ? loadCourts() : Future<ApiException?>.value(null);
  }

  /// Tải sân của cơ sở đang chọn. [keepText]: chọn lại các sân có tên trong [courtText] (khi mở sửa / bỏ đơn).
  Future<ApiException?> loadCourts({bool keepText = false}) async {
    final id = _facilityId;
    if (id == null) return null;
    _courtsLoading = true;
    safeNotify();
    ApiException? error;
    try {
      final courts = await _repo.fetchFacilityCourts(id);
      // Cơ sở đã đổi trong lúc chờ: bỏ kết quả cũ (lần tải của cơ sở mới tự tắt vòng xoay).
      if (isDisposed || id != _facilityId) return null;
      final names = keepText
          ? _courtText.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet()
          : <String>{};
      _courts = courts;
      _courtIds
        ..clear()
        ..addAll(courts.where((c) => names.contains(c.name)).map((c) => c.id));
    } on ApiException catch (e) {
      error = e;
    }
    _courtsLoading = false;
    safeNotify();
    return error;
  }

  void toggleCourt(int id, bool selected) {
    if (selected) {
      _courtIds.add(id);
    } else {
      _courtIds.remove(id);
    }
    safeNotify();
  }

  // NGÀY GIỜ + TRÌNH ĐỘ

  void setDate(DateTime value) {
    _date = value;
    safeNotify();
  }

  void setStart(PostClock value) {
    _start = value;
    safeNotify();
  }

  void setEnd(PostClock value) {
    _end = value;
    safeNotify();
  }

  /// Chọn khoảng trình độ. Không báo lại cho View (bộ chọn tự vẽ lại), chỉ ghi giá trị để gửi.
  void setLevel(int min, int max) {
    _min = min;
    _max = max;
  }

  // LƯU

  /// Kiểm đầu vào rồi tạo/sửa bài. [resolveCover] tải ảnh bìa (nếu đang nằm trên máy) và trả đường dẫn gửi kèm.
  Future<PostSaveResult> save({
    required String title,
    required String description,
    required String cost,
    required String slotsText,
    required Future<String?> Function() resolveCover,
  }) async {
    if (postClockMinutes(_start) >= postClockMinutes(_end) || _start.minute % 30 != 0 || _end.minute % 30 != 0) {
      return const PostSaveResult.invalid('Giờ phải theo mốc 30 phút và giờ kết thúc sau giờ bắt đầu.');
    }
    final slots = int.tryParse(slotsText) ?? 0;
    if (slots < 1 || slots > 20) return const PostSaveResult.invalid('Số người cần từ 1 đến 20.');
    if (!_orderLocked && _facilityId == null) {
      return const PostSaveResult.invalid('Vui lòng chọn cơ sở (tìm trong danh sách cơ sở của ứng dụng).');
    }
    _saving = true;
    safeNotify();
    final body = <String, dynamic>{
      'tieuDe': title.trim(),
      'moTa': description.trim(),
      'trinhDoTu': _min,
      'trinhDoDen': _max,
      'soNguoiCan': slots,
      'anhBia': null,
    };
    final linked = _linked;
    if (linked != null) {
      // Chọn đơn mới: backend tự lấy cơ sở/ngày/giờ/sân/chi phí từ đơn.
      body['maDatSan'] = linked.id;
    } else if (!_orderLocked) {
      // Không có đơn (hoặc vừa bỏ liên kết đơn): gửi cơ sở dự kiến + giờ; chi phí trống → server ghi chữ mặc định.
      body['maDatSan'] = null;
      body['maCoSo'] = _facilityId;
      body['maSan'] = _courtIds.toList();
      body['ngayChoi'] = dateYmd;
      body['gioBatDau'] = postClockText(_start);
      body['gioKetThuc'] = postClockText(_end);
      body['chiPhi'] = cost.trim();
    }
    PostSaveResult result;
    try {
      // Ảnh đang nằm trên máy: giờ mới tải lên server rồi gửi đường dẫn kèm bài.
      body['anhBia'] = await resolveCover();
      final id = postId;
      if (id == null) {
        await _repo.createPost(body);
      } else {
        await _repo.updatePost(id, body);
      }
      result = const PostSaveResult(PostSaveStatus.saved);
    } on ApiException catch (e) {
      result = PostSaveResult(PostSaveStatus.apiError, error: e);
    } catch (_) {
      result = const PostSaveResult(PostSaveStatus.failed);
    }
    _saving = false;
    safeNotify();
    return result;
  }
}
