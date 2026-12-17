import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/time/server_clock.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';

/// Gọi API thanh toán của khách (hóa đơn, ảnh chuyển khoản, hủy đơn chưa thanh toán). Chỉ gọi mạng + đọc JSON.
class PaymentApi {
  PaymentApi._();

  /// Hóa đơn: số tiền, mã QR, trạng thái và thời gian giữ chỗ còn lại.
  static Future<Invoice> fetchInvoice(int bookingId) async {
    final data = await ApiClient.get('/khach/dat-san/$bookingId/hoa-don-nhap');
    final invoice = Invoice.fromJson((data as Map).cast<String, dynamic>());
    ServerClock.syncFromServerEpoch(invoice.gioMayChuEpochMs); // G11.J8.2
    return invoice;
  }

  /// Gửi ảnh chuyển khoản (PNG/JPG ≤5MB). Backend tự gắn mã đơn, tên, SĐT, số tiền
  /// của đơn cho chủ sân; thanh toán chuyển sang `confirming` (đợi xác nhận).
  /// Mỗi lần gửi thêm 1 chứng từ (không xóa ảnh cũ, tối đa 5 ảnh/đơn).
  /// [transferredAt] (tùy chọn): giờ ghi trên biên lai, gửi dạng "YYYY-MM-DD HH:mm"; backend từ chối nếu ở tương lai.
  static Future<void> uploadTransferProof(
    int bookingId,
    List<int> bytes,
    String filename, {
    DateTime? transferredAt,
  }) async {
    await ApiClient.postFileBytes(
      '/thanh-toan/$bookingId/anh-chuyen-khoan',
      field: 'anhChuyenKhoan',
      bytes: bytes,
      filename: filename,
      fields: transferredAt == null ? null : {'thoiDiemChuyen': _formatTransferTime(transferredAt)},
    );
  }

  static String _formatTransferTime(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  /// Hủy CẢ NHÓM đặt khi khách CHƯA gửi ảnh chuyển khoản (`POST /khach/dat-san/:maDatSan/huy`, không kèm tài khoản hoàn).
  /// Backend hủy mọi đơn con theo `MaNhomDat` và nhả slot. Đơn đã gửi ảnh → 409 `PAYMENT_CONFIRMING`
  /// (`ApiException.data` có `soDienThoaiChuSan`, `soDienThoaiPhuChuSan`).
  /// Hủy đơn ĐÃ thanh toán (cần tài khoản nhận hoàn) thuộc lịch đặt: `BookingHistoryApi.cancelBooking` (features/booking_history).
  static Future<void> cancelUnpaidBooking(int bookingId) async {
    await ApiClient.post('/khach/dat-san/$bookingId/huy');
  }
}
