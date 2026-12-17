import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/checkin/model/checkin_model.dart';

/// Gọi API check-in (`POST /khach/dat-san/:id/check-in`) — chỉ gọi mạng và parse JSON.
class CheckInApi {
  CheckInApi._();

  /// Check-in tại sân bằng QR. Chỉ giờ MÁY CHỦ quyết định đúng/sai cửa sổ.
  /// Lỗi nghiệp vụ ném [ApiException] với `code` = QR_INVALID | QR_OUTDATED | NOT_BOOKING_OWNER | WRONG_COURT |
  /// BOOKING_NOT_PAID | BOOKING_NOT_ELIGIBLE | OUT_OF_WINDOW | ALREADY_CHECKED_IN.
  static Future<CheckInResult> checkIn(int bookingId, CheckInQr qr) async {
    final data = await ApiClient.post(
      '/khach/dat-san/$bookingId/check-in',
      body: {
        'maSan': qr.courtId,
        'token': qr.token,
        'phienBan': qr.version,
        'quetLuc': DateTime.now().toUtc().toIso8601String(),
      },
    );
    if (data is Map) return CheckInResult.fromJson(data.cast<String, dynamic>());
    return const CheckInResult();
  }
}
