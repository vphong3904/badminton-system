import 'package:badminton_app/core/network/api_client.dart';

/// Một tab lọc của màn Lịch đặt: mã `loc` gửi backend + nhãn hiển thị.
/// (G11.G4, NGHIEP_VU_G11 §5: 7 tab; backend lọc và sắp xếp, app KHÔNG sắp lại.)
class BookingHistoryFilter {
  final String loc;
  final String label;

  const BookingHistoryFilter(this.loc, this.label);

  static const String all = 'tat_ca';

  static const List<BookingHistoryFilter> tabs = [
    BookingHistoryFilter(all, 'Tất cả'),
    BookingHistoryFilter('sap_dien_ra', 'Sắp diễn ra'),
    BookingHistoryFilter('cho_thanh_toan', 'Chờ thanh toán'),
    BookingHistoryFilter('cho_duyet', 'Chờ duyệt'),
    BookingHistoryFilter('da_hoan_thanh', 'Đã hoàn thành'),
    BookingHistoryFilter('cho_hoan_tien', 'Chờ hoàn tiền'),
    BookingHistoryFilter('da_huy', 'Đã hủy'),
  ];

  static String labelOf(String loc) => tabs.firstWhere((f) => f.loc == loc).label;
}

/// Trạng thái vẽ danh sách của một tab.
enum HistoryListPhase {
  /// Đang tải (hoặc chưa có dữ liệu): vòng xoay giữa màn.
  loading,

  /// Lỗi: thẻ lỗi + Thử lại.
  error,

  /// Có dữ liệu (có thể rỗng).
  ready,
}

/// Kết quả một thao tác của khách trên đơn (xem trước hủy, hủy, từ chối/đồng ý chuyển sân, xóa đánh giá).
enum HistoryActionStatus {
  success,

  /// 409 `PAYMENT_CONFIRMING`: đã gửi ảnh chuyển khoản, chờ chủ sân duyệt → không hủy được, mời liên hệ chủ sân
  /// ([HistoryActionResult.ownerPhone]/[HistoryActionResult.ownerPhone2]).
  contactOwner,

  /// Backend trả lỗi ([HistoryActionResult.error]; lỗi kết nối thì `error.isConnectionError`).
  apiError,

  /// Lỗi không xác định.
  failed,
}

class HistoryActionResult<T> {
  final HistoryActionStatus status;
  final T? value;
  final ApiException? error;
  final String? ownerPhone;
  final String? ownerPhone2;

  const HistoryActionResult._(this.status, {this.value, this.error, this.ownerPhone, this.ownerPhone2});

  const HistoryActionResult.success([T? value]) : this._(HistoryActionStatus.success, value: value);

  const HistoryActionResult.contactOwner({String? ownerPhone, String? ownerPhone2})
      : this._(HistoryActionStatus.contactOwner, ownerPhone: ownerPhone, ownerPhone2: ownerPhone2);

  const HistoryActionResult.apiError(ApiException error) : this._(HistoryActionStatus.apiError, error: error);

  const HistoryActionResult.failed() : this._(HistoryActionStatus.failed);

  bool get isSuccess => status == HistoryActionStatus.success;
}
