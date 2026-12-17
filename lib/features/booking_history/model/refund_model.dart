// Kiểu dữ liệu của luồng hủy đơn + hoàn tiền (chỉ feature booking_history dùng).

/// Tài khoản nhận hoàn tiền khách nhập khi huỷ đơn (bắt buộc nếu đơn được hoàn tiền).
class RefundAccountInput {
  final BankOption bank;
  final String accountNumber;
  final String holderName;

  const RefundAccountInput({required this.bank, required this.accountNumber, required this.holderName});
}

/// Kết quả huỷ đơn (`POST /khach/dat-san/:id/huy`). Tiền hoàn do backend tính theo chính sách:
/// còn trên 24h hoàn 100%, 12–24h (gồm đúng 24h) hoàn 50%, dưới 12h không hoàn.
class CancelResult {
  final bool paid; // đơn đã thanh toán
  final int refundAmount; // soTienHoanDuKien
  final int refundPercent; // tiLeHoan
  final String? message; // thongBao
  final bool canUpdateRefundAccount; // canCapNhatTaiKhoanHoan: có tiền hoàn → mời khách nhập TK nhận

  const CancelResult({
    this.paid = false,
    this.refundAmount = 0,
    this.refundPercent = 0,
    this.message,
    this.canUpdateRefundAccount = false,
  });

  factory CancelResult.fromJson(Map<String, dynamic> j) {
    int asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? 0}') ?? 0;
    return CancelResult(
      paid: j['daThanhToan'] == true,
      refundAmount: asInt(j['soTienHoanDuKien']),
      refundPercent: asInt(j['tiLeHoan']),
      message: j['thongBao']?.toString(),
      canUpdateRefundAccount: j['canCapNhatTaiKhoanHoan'] == true,
    );
  }
}

/// Xem trước huỷ (`GET /khach/dat-san/:id/huy-xem-truoc`): backend tính sẵn, app chỉ hiển thị cảnh báo.
/// Trường hợp: còn trên 24h hoàn 100% · 12–24h hoàn 50% · dưới 12h không hoàn.
class CancelPreview {
  final bool paid; // daThanhToan
  final int refundAmount; // soTienHoan
  final int refundPercent; // tiLeHoan (100 / 50 / 0)
  final int totalPaid; // tongDaTra
  final int sessionCount; // soBuoiHuy (>1 với lịch cố định)
  final int freeHours; // gioMienPhi (24)
  final int halfHours; // gioNuaTien (12)
  final double hoursLeft; // soGioConLai tới buổi gần nhất

  const CancelPreview({
    this.paid = false,
    this.refundAmount = 0,
    this.refundPercent = 0,
    this.totalPaid = 0,
    this.sessionCount = 1,
    this.freeHours = 24,
    this.halfHours = 12,
    this.hoursLeft = 0,
  });

  factory CancelPreview.fromJson(Map<String, dynamic> j) {
    int asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? 0}') ?? 0;
    double asDouble(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? 0}') ?? 0;
    return CancelPreview(
      paid: j['daThanhToan'] == true,
      refundAmount: asInt(j['soTienHoan']),
      refundPercent: asInt(j['tiLeHoan']),
      totalPaid: asInt(j['tongDaTra']),
      sessionCount: asInt(j['soBuoiHuy']) == 0 ? 1 : asInt(j['soBuoiHuy']),
      freeHours: asInt(j['gioMienPhi']) == 0 ? 24 : asInt(j['gioMienPhi']),
      halfHours: asInt(j['gioNuaTien']) == 0 ? 12 : asInt(j['gioNuaTien']),
      hoursLeft: asDouble(j['soGioConLai']),
    );
  }
}

/// Ngân hàng để chọn khi nhập tài khoản nhận hoàn (`GET /tai-khoan/ngan-hang`).
class BankOption {
  final String code; // maNganHang (2-20 ký tự)
  final String name; // tenNganHang

  const BankOption({required this.code, required this.name});

  /// Danh sách dự phòng khi không tải được từ backend.
  static const List<BankOption> fallback = [
    BankOption(code: 'VCB', name: 'Vietcombank'),
    BankOption(code: 'CTG', name: 'VietinBank'),
    BankOption(code: 'BIDV', name: 'BIDV'),
    BankOption(code: 'VBA', name: 'Agribank'),
    BankOption(code: 'MB', name: 'MB Bank'),
    BankOption(code: 'TCB', name: 'Techcombank'),
    BankOption(code: 'ACB', name: 'ACB'),
    BankOption(code: 'VPB', name: 'VPBank'),
    BankOption(code: 'TPB', name: 'TPBank'),
    BankOption(code: 'STB', name: 'Sacombank'),
  ];

  /// Đọc linh hoạt vì backend có thể đặt tên trường khác nhau; bỏ dòng thiếu mã hoặc tên.
  static BankOption? tryFromJson(Map<String, dynamic> j) {
    String? pick(List<String> keys) {
      for (final k in keys) {
        final v = j[k]?.toString().trim() ?? '';
        if (v.isNotEmpty) return v;
      }
      return null;
    }

    final code = pick(['maNganHang', 'ma', 'code']);
    final name = pick(['tenNganHang', 'ten', 'tenVietTat', 'shortName', 'name']);
    if (code == null || name == null) return null;
    return BankOption(code: code, name: name);
  }
}
