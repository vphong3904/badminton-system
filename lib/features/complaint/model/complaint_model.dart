/// Phân loại khiếu nại = lý do khách chọn trong form khiếu nại DUY NHẤT của app.
/// [code] khớp `phanLoai` của backend (complaintService.PHAN_LOAI). Thứ tự khai báo = thứ tự hiện trong form.
/// G17.E: 6 lý do (đổi nhãn cho dễ hiểu, thêm [refundSentNotReceived]); mã `chua_hoan_tien`/`tu_choi_thanh_toan` giữ nguyên.
enum ComplaintCategory {
  slowReview('cham_duyet', 'Chủ sân chậm duyệt'),
  refundDeclined('tu_choi_hoan_tien', 'Chủ sân từ chối hoàn tiền'),
  refundSentNotReceived('da_hoan_chua_nhan', 'Chưa nhận được tiền hoàn'),
  paymentRejected('tu_choi_thanh_toan', 'Đã thanh toán nhưng bị từ chối'),
  refundLate('chua_hoan_tien', 'Chủ sân chậm hoàn tiền'),
  other('khac', 'Lý do khác');

  const ComplaintCategory(this.code, this.label);

  final String code;
  final String label;

  static ComplaintCategory? fromCode(Object? code) {
    for (final c in ComplaintCategory.values) {
      if (c.code == code) return c;
    }
    return null;
  }
}

/// Nhóm xử lý của khiếu nại ở backend: `service` (khiếu nại chủ sân) hoặc `refund` (khoản hoàn). Khách không tự chọn.
enum ComplaintKind { service, refund }

enum ComplaintStatus { pending, upheld, rejected }

/// Một khiếu nại của khách (`GET /khach/khieu-nai`).
class ComplaintItem {
  final int id;
  final String displayCode; // KN000123
  final ComplaintKind kind;
  final ComplaintStatus status;
  final String bookingCode; // maDon
  final int? bookingId; // maDatSan (G11.K10: mở đúng đơn từ thông báo kết quả)
  final ComplaintCategory? category; // phanLoai: lý do khách đã chọn (null nếu backend cũ)
  final bool rejectedPayment; // loaiVuViec == 'tu_choi_thanh_toan': khiếu nại việc bị chủ sân từ chối thanh toán
  final String venueName;
  final String content;
  final String? adminNote; // lý do quản trị viên
  final DateTime? createdAt;
  final DateTime? resolvedAt;

  const ComplaintItem({
    required this.id,
    required this.displayCode,
    required this.kind,
    required this.status,
    required this.bookingCode,
    this.bookingId,
    this.category,
    this.rejectedPayment = false,
    required this.venueName,
    required this.content,
    this.adminNote,
    this.createdAt,
    this.resolvedAt,
  });

  String get kindLabel =>
      category?.label ??
      (kind == ComplaintKind.refund
          ? 'Chủ sân chậm hoàn tiền'
          : (rejectedPayment ? 'Đã thanh toán nhưng bị từ chối' : 'Chủ sân chậm duyệt'));

  String get statusLabel => switch (status) {
        ComplaintStatus.pending => 'Đang chờ xử lý',
        ComplaintStatus.upheld => 'Khiếu nại được chấp nhận',
        ComplaintStatus.rejected => 'Chưa thấy vi phạm',
      };

  factory ComplaintItem.fromJson(Map<String, dynamic> j) {
    DateTime? dt(dynamic v) =>
        v == null ? null : DateTime.tryParse(v.toString().replaceFirst(' ', 'T'));
    final id = int.tryParse('${j['maKhieuNai']}') ?? 0;
    return ComplaintItem(
      id: id,
      displayCode: (j['maKhieuNaiHienThi'] ?? 'KN${id.toString().padLeft(6, '0')}').toString(),
      kind: j['loai'] == 'refund' ? ComplaintKind.refund : ComplaintKind.service,
      status: switch (j['trangThai']) {
        'upheld' => ComplaintStatus.upheld,
        'rejected' => ComplaintStatus.rejected,
        _ => ComplaintStatus.pending,
      },
      bookingCode: (j['maDon'] ?? '').toString(),
      bookingId: int.tryParse('${j['maDatSan']}'),
      category: ComplaintCategory.fromCode(j['phanLoai']),
      rejectedPayment: j['loaiVuViec'] == 'tu_choi_thanh_toan',
      venueName: (j['tenCoSo'] ?? '').toString(),
      content: (j['noiDung'] ?? '').toString(),
      adminNote: (j['ghiChuQuanTri'] ?? '').toString().trim().isEmpty ? null : j['ghiChuQuanTri'].toString(),
      createdAt: dt(j['ngayTao']),
      resolvedAt: dt(j['ngayXuLy']),
    );
  }
}
