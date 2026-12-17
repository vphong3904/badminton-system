/// Kết quả tạo đơn đặt sân.
class CreatedBooking {
  final int bookingId; // maDatSan
  final String orderCode; // maDon (cũng là nội dung chuyển khoản)
  final int totalAmount;
  final int? groupId; // maNhomDat (đặt nhiều sân/khung giờ); null với API cũ
  final int itemCount; // số đơn con (cụm) trong nhóm

  const CreatedBooking({
    required this.bookingId,
    required this.orderCode,
    required this.totalAmount,
    this.groupId,
    this.itemCount = 1,
  });

  factory CreatedBooking.fromJson(Map<String, dynamic> json) {
    final first = ((json['cacDon'] as List).first as Map).cast<String, dynamic>();
    return CreatedBooking(
      bookingId: (first['maDatSan'] as num).toInt(),
      orderCode: first['maDon'] as String,
      totalAmount: (json['tongTien'] as num).toInt(),
      groupId: (json['maNhomDat'] as num?)?.toInt(),
      itemCount: (json['cacDon'] as List).length,
    );
  }
}
