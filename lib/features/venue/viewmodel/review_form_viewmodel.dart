import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/venue/data/venue_repository.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';

/// Kết quả một lần bấm "Gửi đánh giá" / "Lưu thay đổi" ([ReviewFormViewModel.submit]).
enum ReviewSubmitStatus {
  /// Đã gửi: View đóng bảng trả `true`.
  sent,

  /// Đầu vào chưa hợp lệ, lỗi nghiệp vụ hoặc lỗi khác: nội dung ở [ReviewFormViewModel.error].
  failed,

  /// Mất kết nối: View hiện thẻ + banner đỏ đáy với nút Thử lại (giữ nguyên số sao + bình luận đang nhập).
  connectionError,

  /// Đang gửi dở, bỏ qua lần bấm này.
  ignored,
}

class ReviewSubmitResult {
  final ReviewSubmitStatus status;

  /// Lỗi gốc khi [status] = `connectionError` (đưa cho `handleNetworkError`).
  final ApiException? error;

  const ReviewSubmitResult(this.status, [this.error]);
}

/// State + logic của bảng viết/sửa đánh giá (1–5 sao + bình luận ≤ 1000 ký tự) cho 1 đơn đã hoàn thành.
/// Văn bản bình luận do View giữ (`TextEditingController`) và truyền vào [submit].
class ReviewFormViewModel extends SafeChangeNotifier {
  ReviewFormViewModel({
    required this.bookingId,
    required this.venueId,
    this.editing = false,
    int initialStars = 0,
    VenueRepository? repository,
  })  : _stars = initialStars.clamp(0, 5),
        _repo = repository ?? VenueRepository.instance;

  /// Đơn đang giữ đánh giá (khi sửa) hoặc đơn được đánh giá (khi gửi mới).
  final int bookingId;
  final int venueId;
  final bool editing;
  final VenueRepository _repo;

  int _stars;
  bool _sending = false;
  bool _alreadyReviewed = false; // 409 REVIEW_EXISTS/EDIT_EXPIRED/HIDDEN → chỉ còn nút Đóng
  String? _error;

  int get stars => _stars;
  bool get sending => _sending;
  bool get alreadyReviewed => _alreadyReviewed;
  String? get error => _error;

  void setStars(int value) {
    _stars = value;
    safeNotify();
  }

  Future<ReviewSubmitResult> submit(String content) async {
    if (_sending) return const ReviewSubmitResult(ReviewSubmitStatus.ignored);
    final text = content.trim();
    // Kiểm ở máy khách trước khi gọi API.
    if (_stars < 1) {
      _error = 'Vui lòng chọn số sao.';
      safeNotify();
      return const ReviewSubmitResult(ReviewSubmitStatus.failed);
    }
    if (text.length > 1000) {
      _error = 'Bình luận tối đa 1000 ký tự.';
      safeNotify();
      return const ReviewSubmitResult(ReviewSubmitStatus.failed);
    }
    _sending = true;
    _error = null;
    safeNotify();
    try {
      await _repo.submitReview(
        venueId: venueId,
        bookingId: bookingId,
        stars: _stars,
        content: text,
        editing: editing,
      );
      return const ReviewSubmitResult(ReviewSubmitStatus.sent);
    } on ApiException catch (e) {
      if (e.isConnectionError) {
        _sending = false;
        safeNotify();
        return ReviewSubmitResult(ReviewSubmitStatus.connectionError, e);
      }
      // 409: BOOKING_NOT_COMPLETED / PAYMENT_NOT_COMPLETED / REVIEW_EXISTS / REVIEW_EDIT_EXPIRED /
      // REVIEW_HIDDEN — hiện đúng `message` backend trả về.
      _sending = false;
      _alreadyReviewed = e.code == 'REVIEW_EXISTS' ||
          e.code == 'REVIEW_EDIT_EXPIRED' ||
          e.code == 'REVIEW_HIDDEN'; // chỉ còn nút Đóng
      _error = e.message;
      safeNotify();
      return const ReviewSubmitResult(ReviewSubmitStatus.failed);
    } catch (_) {
      _sending = false;
      _error = 'Không thể gửi đánh giá. Vui lòng thử lại.';
      safeNotify();
      return const ReviewSubmitResult(ReviewSubmitStatus.failed);
    }
  }
}
