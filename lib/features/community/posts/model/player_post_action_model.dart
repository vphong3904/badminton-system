import 'package:badminton_app/core/network/api_client.dart' show ApiException;

/// Kiểu kết quả/đầu vào dùng giữa View ⇄ ViewModel của nhánh Tìm người chơi (R11.2).
/// Thuần Dart: ViewModel không import Flutter nên không dùng `TimeOfDay`.

/// Giờ trong ngày (form bài dùng mốc 30 phút).
typedef PostClock = ({int hour, int minute});

int postClockMinutes(PostClock time) => time.hour * 60 + time.minute;

String postClockText(PostClock time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

/// Kết quả một nút hành động ở màn chi tiết (tham gia, rời, đóng tuyển...): [error] null = thành công.
class PostActionResult {
  final ApiException? error;
  const PostActionResult([this.error]);

  bool get ok => error == null;
}

enum PostSaveStatus { saved, invalid, apiError, failed }

/// Kết quả bấm Lưu bài: View tự điều hướng/hiện toast theo [status].
class PostSaveResult {
  final PostSaveStatus status;

  /// Câu báo lỗi kiểm đầu vào khi [status] = invalid.
  final String? message;

  /// Lỗi máy chủ khi [status] = apiError.
  final ApiException? error;

  const PostSaveResult(this.status, {this.message, this.error});

  const PostSaveResult.invalid(String text)
      : status = PostSaveStatus.invalid,
        message = text,
        error = null;
}

/// Giá trị ô nhập của form khi mở sửa bài: View đổ vào các `TextEditingController`.
class PlayerPostFormValues {
  final String title;
  final String description;
  final String cost;
  final String slots;
  final String coverRemote;

  const PlayerPostFormValues({
    required this.title,
    required this.description,
    required this.cost,
    required this.slots,
    required this.coverRemote,
  });
}

/// Kết quả tải bài để sửa. [courtsLoad] là lần tải danh sách sân chạy nền (nếu có): View chờ rồi báo lỗi.
class PostFormLoadResult {
  final PlayerPostFormValues? values;
  final ApiException? error;
  final Future<ApiException?>? courtsLoad;

  const PostFormLoadResult({this.values, this.error, this.courtsLoad});
}
