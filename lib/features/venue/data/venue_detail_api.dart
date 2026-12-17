import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/venue/model/venue_detail_model.dart';

/// Gọi API chi tiết cơ sở, bảng giá, đánh giá. Chỉ gọi mạng + đọc JSON;
/// cache, bản lưu offline, huỷ cache sau khi gửi đánh giá: xem `VenueRepository`.
class VenueDetailApi {
  VenueDetailApi._();

  static const int pageSize = 20;

  /// `GET /khach/co-so/:maCoSo` (JSON thô, để Repository ghi bản lưu offline).
  /// [timeout] ngắn (~8 giây) khi đã có bản lưu (G11.I1). Trả null nếu máy chủ trả dữ liệu không phải object.
  static Future<Map<String, dynamic>?> fetchDetailRaw(int venueId, {Duration? timeout}) async {
    final data = await ApiClient.get(
      '/khach/co-so/$venueId',
      authenticated: false,
      timeout: timeout,
    );
    return data is Map ? data.cast<String, dynamic>() : null;
  }

  /// `GET /khach/co-so/:maCoSo/danh-gia?trang&soLuong` (công khai).
  /// 404 (cơ sở ngừng hoạt động) → coi như chưa có đánh giá.
  static Future<ReviewPage> fetchReviews(int venueId, {int page = 1}) async {
    try {
      final data = await ApiClient.get(
        '/khach/co-so/$venueId/danh-gia',
        query: {'trang': '$page', 'soLuong': '$pageSize'},
        authenticated: false,
      );
      final map = data is Map ? data.cast<String, dynamic>() : const <String, dynamic>{};
      final list = data is List
          ? data
          : (map['danhSach'] is List ? map['danhSach'] as List : const []);
      final items = <VenueReview>[
        for (final item in list)
          if (item is Map) VenueReview.fromJson(item.cast<String, dynamic>()),
      ];
      return ReviewPage(
        items: items,
        page: (map['trang'] as num?)?.toInt() ?? page,
        total: (map['tongSo'] as num?)?.toInt() ?? items.length,
      );
    } on ApiException catch (e) {
      if (e.isNotFound) return ReviewPage.empty;
      rethrow;
    }
  }

  /// `POST /khach/dat-san/:maDatSan/danh-gia` → 201. Chỉ đơn `completed` đã
  /// thanh toán, mỗi đơn 1 lần. Lỗi 409: `BOOKING_NOT_COMPLETED`,
  /// `PAYMENT_NOT_COMPLETED`, `REVIEW_EXISTS` (đọc `ApiException.code`).
  static Future<ReviewResult> postReview({
    required int bookingId,
    required int stars,
    String? content,
  }) async {
    final data = await ApiClient.post(
      '/khach/dat-san/$bookingId/danh-gia',
      body: {
        'soSao': stars,
        if (content != null && content.trim().isNotEmpty)
          'noiDung': content.trim(),
      },
    );
    final map = data is Map ? data.cast<String, dynamic>() : const <String, dynamic>{};
    return ReviewResult(
      rating: double.tryParse(map['diemTrungBinh']?.toString() ?? ''),
      count: (map['soDanhGia'] as num?)?.toInt(),
    );
  }

  /// `PATCH /khach/dat-san/:maDatSan/danh-gia` — sửa đánh giá của mình (trong 7 ngày). `bookingId` là buổi
  /// đang giữ đánh giá (`Booking.reviewBookingId`). Lỗi 409: `REVIEW_EDIT_EXPIRED`, `REVIEW_HIDDEN`.
  static Future<ReviewResult> updateReview({
    required int bookingId,
    required int stars,
    String? content,
  }) async {
    final data = await ApiClient.patch(
      '/khach/dat-san/$bookingId/danh-gia',
      // noiDung rỗng = xoá bình luận.
      body: {'soSao': stars, 'noiDung': (content ?? '').trim()},
    );
    final map = data is Map ? data.cast<String, dynamic>() : const <String, dynamic>{};
    return ReviewResult(
      rating: double.tryParse(map['diemTrungBinh']?.toString() ?? ''),
      count: (map['soDanhGia'] as num?)?.toInt(),
    );
  }

  /// `DELETE /khach/dat-san/:maDatSan/danh-gia` — xoá đánh giá của mình, sau đó được đánh giá lại.
  static Future<void> deleteReview(int bookingId) async {
    await ApiClient.delete('/khach/dat-san/$bookingId/danh-gia');
  }

  /// `GET /khach/san/:maSan` → dòng bảng giá (JSON thô, để Repository ghi bản lưu offline).
  static Future<List<Map<String, dynamic>>> fetchPricesRaw(int courtId, {Duration? timeout}) async {
    final data = await ApiClient.get(
      '/khach/san/$courtId',
      authenticated: false,
      timeout: timeout,
    );
    if (data is Map && data['bangGia'] is List) {
      return [
        for (final item in data['bangGia'] as List)
          if (item is Map) item.cast<String, dynamic>(),
      ];
    }
    return const <Map<String, dynamic>>[];
  }

  /// Đọc JSON bảng giá thành [PriceRow].
  static List<PriceRow> parsePrices(List<Map<String, dynamic>> raw) {
    String hm(Object? v) {
      final t = v?.toString() ?? '';
      return t.length >= 5 ? t.substring(0, 5) : t;
    }

    return [
      for (final item in raw)
        PriceRow(
          day: (item['thu'] as num?)?.toInt(),
          dayType: item['loaiNgay']?.toString() ?? '',
          customerType: item['loaiKhach']?.toString() ?? '',
          start: hm(item['gioBatDau']),
          end: hm(item['gioKetThuc']),
          pricePerHour: (item['giaMoiGio'] as num?)?.toInt() ?? 0,
        ),
    ];
  }
}
