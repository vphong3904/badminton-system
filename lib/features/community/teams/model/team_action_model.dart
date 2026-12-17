import 'package:badminton_app/core/network/api_client.dart' show ApiException;

/// Kiểu kết quả/đầu vào dùng giữa View ⇄ ViewModel của nhánh Đội nhóm (R11.2 lượt B).
/// Thuần Dart: ViewModel không import Flutter.

/// Kết quả một nút hành động ở màn chi tiết đội (rời, duyệt, chuyển quyền, giải tán...): [error] null = thành công.
class TeamActionResult {
  final ApiException? error;
  const TeamActionResult([this.error]);

  bool get ok => error == null;
}

enum TeamSaveStatus { saved, invalid, apiError, failed }

/// Kết quả bấm Lưu nhóm: View tự điều hướng/hiện toast theo [status].
class TeamSaveResult {
  final TeamSaveStatus status;

  /// Câu báo lỗi kiểm đầu vào khi [status] = invalid.
  final String? message;

  /// Lỗi máy chủ khi [status] = apiError.
  final ApiException? error;

  const TeamSaveResult(this.status, {this.message, this.error});

  const TeamSaveResult.invalid(String text)
      : status = TeamSaveStatus.invalid,
        message = text,
        error = null;
}

/// Giá trị ô nhập của form khi mở sửa nhóm: View đổ vào các `TextEditingController`.
class TeamFormValues {
  final String name;
  final String description;
  final String rules;
  final String avatarRemote;
  final String maxMembers;

  const TeamFormValues({
    required this.name,
    required this.description,
    required this.rules,
    required this.avatarRemote,
    required this.maxMembers,
  });
}

/// Kết quả tải nhóm để sửa: [values] null khi lỗi hoặc không phải chế độ sửa.
class TeamFormLoadResult {
  final TeamFormValues? values;
  final ApiException? error;

  const TeamFormLoadResult({this.values, this.error});
}

/// Kết quả bấm "Tham gia nhóm": [pending] = nhóm cần duyệt, yêu cầu đã gửi (chờ trưởng nhóm); false = đã vào nhóm.
class TeamJoinResult {
  final ApiException? error;
  final bool pending;

  const TeamJoinResult({this.error, this.pending = false});

  bool get ok => error == null;
}
