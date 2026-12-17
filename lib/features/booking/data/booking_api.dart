import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/utils/time_utils.dart';
import 'package:badminton_app/features/booking/model/booking_cluster_model.dart';
import 'package:badminton_app/features/booking/model/created_booking_model.dart';
import 'package:badminton_app/features/booking/model/schedule_model.dart';

// API

/// Gọi các API đặt sân của khách (lịch trống theo ngày, đặt nhiều sân). Chỉ gọi mạng + đọc JSON.
///
/// Đi qua `BookingRepository`. Hóa đơn / ảnh chuyển khoản / hủy đơn chưa thanh toán ở `features/payment/data/payment_api.dart`;
/// danh sách lịch đặt, hủy đơn đã trả, chuyển sân, tài khoản nhận hoàn ở `features/booking_history/data/booking_history_api.dart` (R10).
class BookingApi {
  BookingApi._();

  /// Lịch tất cả sân của cơ sở trong một ngày (không cần đăng nhập).
  static Future<VenueSchedule> fetchSchedule(int venueId, DateTime date) async {
    final data = await ApiClient.get(
      '/khach/co-so/$venueId/lich-ngay',
      query: {'ngay': toApiDate(date)},
      authenticated: false,
    );
    return VenueSchedule.fromJson((data as Map).cast<String, dynamic>());
  }

  /// Đặt NHIỀU sân / nhiều khung giờ trong một ngày, thanh toán một QR (`POST /khach/dat-san/nhieu`).
  /// Tất cả hoặc không: 409 `cacCumTrung` → [ApiException.data] (đọc bằng [ConflictCluster.listFrom]).
  static Future<CreatedBooking> createMultiBooking({
    required int venueId,
    required DateTime date,
    required List<BookingCluster> clusters,
    required String name,
    required String phone,
    String? note,
  }) async {
    final trimmedNote = note?.trim() ?? '';
    final data = await ApiClient.post(
      '/khach/dat-san/nhieu',
      body: {
        'maCoSo': venueId,
        'ngay': toApiDate(date),
        'tenKhach': name.trim(),
        'soDienThoai': phone,
        if (trimmedNote.isNotEmpty) 'ghiChu': trimmedNote,
        'cacMuc': [for (final cluster in clusters) cluster.toApiItem()],
      },
    );
    return CreatedBooking.fromJson((data as Map).cast<String, dynamic>());
  }
}
