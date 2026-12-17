import 'package:badminton_app/shared/model/booking_model.dart';

/// Các thao tác của khách trên một đơn ở màn Lịch đặt: thẻ đơn và chi tiết đơn chỉ gọi giao diện này,
/// việc thật (hộp thoại, gọi ViewModel, điều hướng) do `BookingHistoryActionRunner` (view/screens) làm.
abstract class BookingActions {
  /// Mở bảng chi tiết đơn.
  void showDetail(Booking booking);

  void review(Booking booking);
  void editReview(Booking booking);
  void deleteReview(Booking booking);

  void scanCheckIn(Booking booking);
  void complain(Booking booking);
  void cancel(Booking booking);
  void pay(Booking booking);

  void acceptCourtMove(Booking booking);
  void rejectCourtMove(Booking booking);

  /// Nhập / sửa tài khoản nhận hoàn của đơn.
  void openRefundAccount(Booking booking);

  /// Xem ảnh chứng từ chủ sân đã chuyển hoàn.
  void showRefundProof(String path);

  /// Mở màn "Khiếu nại của tôi".
  void openMyComplaints();

  /// Thẻ chờ duyệt có đồng hồ về 0 → tải lại ngầm.
  void onConfirmCountdownZero();
}
