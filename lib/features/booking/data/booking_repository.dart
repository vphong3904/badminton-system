import 'package:badminton_app/features/booking/data/booking_api.dart';
import 'package:badminton_app/features/booking/model/booking_cluster_model.dart';
import 'package:badminton_app/features/booking/model/created_booking_model.dart';
import 'package:badminton_app/features/booking/model/schedule_model.dart';

/// Nguồn dữ liệu cho luồng đặt sân: lịch trống của cơ sở theo ngày và tạo đơn nhiều sân/khung giờ.
///
/// Hiện chỉ chuyển tiếp tới [BookingApi] (lịch phải luôn mới, đặt sân bắt buộc online nên không cache,
/// không lưu offline). Giữ lớp này để ViewModel (R8.2/R8.3) không phụ thuộc trực tiếp vào Api.
///
/// Dùng chung một instance ([instance]).
class BookingRepository {
  BookingRepository();

  static final BookingRepository instance = BookingRepository();

  /// Lịch tất cả sân của cơ sở [venueId] trong ngày [date] (không cần đăng nhập).
  Future<VenueSchedule> fetchSchedule(int venueId, DateTime date) =>
      BookingApi.fetchSchedule(venueId, date);

  /// Đặt nhiều sân / nhiều khung giờ trong một ngày, thanh toán một QR.
  /// Tất cả hoặc không: 409 `cacCumTrung` → `ApiException.data` (đọc bằng `ConflictCluster.listFrom`).
  Future<CreatedBooking> createMultiBooking({
    required int venueId,
    required DateTime date,
    required List<BookingCluster> clusters,
    required String name,
    required String phone,
    String? note,
  }) =>
      BookingApi.createMultiBooking(
        venueId: venueId,
        date: date,
        clusters: clusters,
        name: name,
        phone: phone,
        note: note,
      );
}
