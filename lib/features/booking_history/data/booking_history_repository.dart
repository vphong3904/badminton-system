import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/booking_history/data/booking_history_api.dart';
import 'package:badminton_app/features/booking_history/model/refund_model.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Xóa đánh giá của mình (`bookingId` là buổi đang giữ đánh giá). Do `main.dart` cấp từ feature venue,
/// vì lịch đặt không import `venue`.
typedef DeleteReviewAction = Future<void> Function({required int venueId, required int bookingId});

/// Nguồn dữ liệu cho màn Lịch đặt: danh sách đơn (cả theo từng bộ lọc), xem trước/hủy đơn, chuyển sân,
/// ngân hàng + tài khoản nhận hoàn, xóa đánh giá.
///
/// Lịch đặt BẮT BUỘC có mạng (G11.I10): không cache, không lưu offline. Dùng chung một instance ([instance]),
/// lắp ở `main()` bằng [setup].
class BookingHistoryRepository {
  BookingHistoryRepository({required DeleteReviewAction deleteReview}) : _deleteReview = deleteReview;

  final DeleteReviewAction _deleteReview;

  static BookingHistoryRepository? _instance;

  static BookingHistoryRepository get instance =>
      _instance ?? (throw StateError('BookingHistoryRepository chưa được lắp trong main().'));

  static void setup(BookingHistoryRepository repository) => _instance = repository;

  /// Danh sách lịch đặt của khách. [loc] = mã bộ lọc backend (bỏ trống = tất cả).
  Future<List<Booking>> fetchMyBookings(List<Court> venues, {String? loc}) =>
      BookingHistoryApi.fetchMyBookings(venues, loc: loc);

  /// Xem trước tiền hoàn nếu hủy ngay bây giờ (không ghi DB).
  Future<CancelPreview> previewCancel(int bookingId) => BookingHistoryApi.previewCancel(bookingId);

  /// Hủy đơn. Đơn được hoàn tiền thì BẮT BUỘC [refundAccount].
  Future<CancelResult> cancelBooking(int bookingId, {RefundAccountInput? refundAccount}) =>
      BookingHistoryApi.cancelBooking(bookingId, refundAccount: refundAccount);

  Future<CancelResult> rejectCourtMove(int bookingId) => BookingHistoryApi.rejectCourtMove(bookingId);

  Future<void> acceptCourtMove(int bookingId) => BookingHistoryApi.acceptCourtMove(bookingId);

  /// Ngân hàng cho ô chọn (lỗi/rỗng → danh sách dự phòng).
  Future<List<BankOption>> fetchBanks() => BookingHistoryApi.fetchBanks();

  Future<void> updateRefundAccount(
    int bookingId, {
    required BankOption bank,
    required String accountNumber,
    required String holderName,
  }) =>
      BookingHistoryApi.updateRefundAccount(
        bookingId,
        bank: bank,
        accountNumber: accountNumber,
        holderName: holderName,
      );

  /// Đường dẫn tương đối của ảnh (vd ảnh chứng từ hoàn tiền) → địa chỉ đầy đủ ghép với backend.
  String resolveFileUrl(String path) => ApiClient.resolveFileUrl(path);

  Future<void> deleteReview({required int venueId, required int bookingId}) =>
      _deleteReview(venueId: venueId, bookingId: bookingId);
}
