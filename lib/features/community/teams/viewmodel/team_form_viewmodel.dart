import 'package:badminton_app/core/data/vn_locations.dart';
import 'package:badminton_app/core/network/api_client.dart' show ApiException;
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';
import 'package:badminton_app/features/community/teams/data/teams_repository.dart';
import 'package:badminton_app/features/community/teams/model/team_action_model.dart';

/// State + logic của form Tạo / Sửa đội nhóm: tải nhóm để sửa, khu vực (Tỉnh → Quận), khoảng trình độ, chế độ
/// tham gia, kiểm đầu vào rồi gửi. Các ô chữ (tên, mô tả, nội quy, số thành viên) và ảnh đại diện do View giữ
/// (`TextEditingController`, `CoverImageController`); View truyền chữ vào [save] và nhận giá trị ban đầu từ [load].
/// Không giữ context: toast / điều hướng do View làm theo kết quả.
class TeamFormViewModel extends SafeChangeNotifier {
  TeamFormViewModel({this.teamId, TeamsRepository? repository})
      : _repo = repository ?? const TeamsRepository(),
        _loading = teamId != null;

  /// Số thành viên tối đa mặc định khi tạo mới.
  static const String defaultMaxMembers = '30';

  final int? teamId;
  final TeamsRepository _repo;

  bool get editing => teamId != null;

  int _min = 1;
  int _maxLevel = 8;
  String _mode = 'free';
  // G17.G6 — khu vực dạng chọn (Tỉnh → Quận), không gõ tay.
  String? _province;
  String? _district;
  String? _provinceError;
  String? _districtError;
  bool _loading;
  bool _saving = false;

  int get levelMin => _min;
  int get levelMax => _maxLevel;
  String get mode => _mode;
  String? get province => _province;
  String? get district => _district;
  String? get provinceError => _provinceError;
  String? get districtError => _districtError;
  bool get loading => _loading;
  bool get saving => _saving;

  // TẢI NHÓM ĐỂ SỬA

  /// Mở sửa nhóm: tải chi tiết, nạp state, trả giá trị ô nhập cho View đổ vào controller. Không sửa nhóm thì trả
  /// kết quả rỗng.
  Future<TeamFormLoadResult> load() async {
    final id = teamId;
    if (id == null) return const TeamFormLoadResult();
    _loading = true;
    safeNotify();
    TeamFormValues? values;
    ApiException? error;
    try {
      final d = await _repo.fetchTeam(id);
      // Đội cũ gõ tay (BE trả null) hoặc tỉnh/quận ngoài danh mục → để trống, bắt chọn lại.
      final tinh = communityStr(d['tinhThanh']);
      final quan = communityStr(d['quanHuyen']);
      if (vnLocations.containsKey(tinh)) {
        _province = tinh;
        _district = vnLocations[tinh]!.contains(quan) ? quan : null;
      } else {
        _province = null;
        _district = null;
      }
      _min = communityInt(d['trinhDoTu']).clamp(1, 8).toInt();
      _maxLevel = communityInt(d['trinhDoDen']).clamp(1, 8).toInt();
      final joinMode = communityStr(d['cheDoThamGia']);
      _mode = joinMode.isEmpty ? 'free' : joinMode;
      values = TeamFormValues(
        name: communityStr(d['tenNhom']),
        description: communityStr(d['moTa']),
        rules: communityStr(d['noiQuy']),
        avatarRemote: communityStr(d['anhDaiDien']),
        maxMembers: '${d['soThanhVienToiDa'] ?? 30}',
      );
    } on ApiException catch (e) {
      error = e;
    }
    if (isDisposed) return TeamFormLoadResult(values: values, error: error);
    _loading = false;
    safeNotify();
    return TeamFormLoadResult(values: values, error: error);
  }

  // KHU VỰC + TRÌNH ĐỘ + CHẾ ĐỘ

  void setRegion(String? province, String? district) {
    _province = province;
    _district = district;
    _provinceError = null;
    _districtError = null;
    safeNotify();
  }

  /// Chọn khoảng trình độ. Không báo lại cho View (bộ chọn tự vẽ lại), chỉ ghi giá trị để gửi.
  void setLevel(int min, int max) {
    _min = min;
    _maxLevel = max;
  }

  void setMode(String value) {
    _mode = value;
    safeNotify();
  }

  /// Kiểm đã chọn Tỉnh/Quận chưa (hiện lỗi dưới bộ chọn). Trả true nếu hợp lệ.
  bool validateRegion() {
    _provinceError = _province == null ? 'Chọn Tỉnh/Thành phố' : null;
    _districtError = _province != null && _district == null ? 'Chọn Quận/Huyện' : null;
    safeNotify();
    return _provinceError == null && _districtError == null;
  }

  // LƯU

  /// Kiểm số thành viên rồi tạo/sửa nhóm. View đã kiểm form + [validateRegion] trước. [resolveAvatar] tải ảnh
  /// (nếu đang nằm trên máy) và trả đường dẫn gửi kèm.
  Future<TeamSaveResult> save({
    required String name,
    required String description,
    required String rules,
    required String maxText,
    required Future<String?> Function() resolveAvatar,
  }) async {
    final n = int.tryParse(maxText) ?? 0;
    if (n < 1 || n > 500) return const TeamSaveResult.invalid('Số thành viên tối đa từ 1 đến 500.');
    _saving = true;
    safeNotify();
    final body = <String, dynamic>{
      'tenNhom': name.trim(),
      'anhDaiDien': null,
      'moTa': description.trim(),
      'tinhThanh': _province,
      'quanHuyen': _district,
      'trinhDoTu': _min,
      'trinhDoDen': _maxLevel,
      'soThanhVienToiDa': n,
      'cheDoThamGia': _mode,
      'noiQuy': rules.trim(),
    };
    TeamSaveResult result;
    try {
      body['anhDaiDien'] = await resolveAvatar();
      final id = teamId;
      if (id == null) {
        await _repo.createTeam(body);
      } else {
        await _repo.updateTeam(id, body);
      }
      result = const TeamSaveResult(TeamSaveStatus.saved);
    } on ApiException catch (e) {
      result = TeamSaveResult(TeamSaveStatus.apiError, error: e);
    } catch (_) {
      result = const TeamSaveResult(TeamSaveStatus.failed);
    }
    _saving = false;
    safeNotify();
    return result;
  }
}
