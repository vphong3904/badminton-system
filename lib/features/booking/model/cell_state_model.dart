/// Trạng thái hiển thị của một ô (sân × khung giờ) trên bảng lịch đặt sân.
enum BookingCellState {
  /// Còn trống, chọn được.
  free,

  /// Đã có người đặt / đang giữ chỗ.
  booked,

  /// Chủ sân khóa.
  locked,

  /// Giờ đã qua.
  past,

  /// Chưa có bảng giá cho khung giờ này.
  noPrice,

  /// Khách đang chọn.
  selected,

  /// Sân tạm đóng.
  closed,
}
