/// Kết quả check-in QR (`POST /khach/dat-san/:id/check-in`).
class CheckInResult {
  final DateTime? checkedInAt; // thoiDiemCheckIn
  final String? statusLabel; // nhanTrangThai (G17: QR không còn tự xác nhận đơn nên bỏ `daTuXacNhanDon`)

  const CheckInResult({this.checkedInAt, this.statusLabel});

  factory CheckInResult.fromJson(Map<String, dynamic> j) => CheckInResult(
        checkedInAt: DateTime.tryParse('${j['thoiDiemCheckIn'] ?? ''}'),
        statusLabel: j['nhanTrangThai']?.toString(),
      );
}

/// Nội dung mã QR check-in tại sân: `bc1:<maSan>:<phienBan>:<token>` (QR thanh toán là mã khác).
class CheckInQr {
  final int courtId;
  final int version;
  final String token;

  const CheckInQr({required this.courtId, required this.version, required this.token});

  /// null nếu không đúng định dạng (vd khách quét nhầm QR chuyển khoản/QR lạ).
  static CheckInQr? tryParse(String? raw) {
    final text = raw?.trim() ?? '';
    if (!text.startsWith('bc1:')) return null;
    final parts = text.split(':');
    if (parts.length != 4) return null;
    final courtId = int.tryParse(parts[1]);
    final version = int.tryParse(parts[2]);
    if (courtId == null || version == null || parts[3].isEmpty) return null;
    return CheckInQr(courtId: courtId, version: version, token: parts[3]);
  }
}
