import 'package:flutter/material.dart' show DateUtils;

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/api_routes.dart';
import 'package:badminton_app/core/time/server_clock.dart';
import 'package:badminton_app/core/utils/time_utils.dart';
import 'package:badminton_app/features/booking_history/model/refund_model.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Gọi API lịch đặt của khách: danh sách đơn, xem trước/hủy đơn, đồng ý/từ chối chuyển sân, ngân hàng + tài khoản nhận hoàn.
/// Chỉ gọi mạng + đọc JSON; ViewModel đi qua `BookingHistoryRepository`.
class BookingHistoryApi {
  BookingHistoryApi._();

  /// Đường dẫn lấy danh sách đơn đặt sân của khách đang đăng nhập.
  /// Đổi tại đây nếu backend dùng route khác.
  static const String myBookingsPath = ApiRoutes.myBookings;

  /// Danh sách lịch đặt của khách (cần đăng nhập). [venues] dùng để gắn
  /// thông tin cơ sở (tên, địa chỉ...) vào từng lịch.
  /// [loc] = bộ lọc backend (G11.D: tat_ca, sap_dien_ra, cho_thanh_toan, cho_duyet, da_xac_nhan, da_hoan_thanh,
  /// cho_hoan_tien, da_huy); backend lọc VÀ sắp xếp, app không sắp lại. Bỏ trống = tat_ca.
  static Future<List<Booking>> fetchMyBookings(List<Court> venues, {String? loc}) async {
    final data = await ApiClient.get(
      myBookingsPath,
      query: (loc == null || loc == 'tat_ca') ? null : {'loc': loc},
    );
    final list = data is List
        ? data
        : (data is Map ? (data['danhSach'] ?? data['cacDon'] ?? const []) : const []);

    final result = <Booking>[];
    int? serverEpochMs;
    for (final item in list as List) {
      if (item is! Map) continue;
      final booking = _bookingFromJson(item.cast<String, dynamic>(), venues);
      if (booking != null) {
        result.add(booking);
        // Mọi dòng cùng một lần truy vấn nên cùng giờ máy chủ; lấy giá trị lớn nhất cho chắc.
        final epoch = booking.gioMayChuEpochMs;
        if (epoch != null && (serverEpochMs == null || epoch > serverEpochMs)) serverEpochMs = epoch;
      }
    }
    ServerClock.syncFromServerEpoch(serverEpochMs); // G11.J8.2
    return result;
  }

  static Booking? _bookingFromJson(Map<String, dynamic> j, List<Court> venues) {
    final bookingId = _asInt(j['maDatSan']);
    if (bookingId == null) return null;

    final venueId = _asInt(j['maCoSo']);
    Court? court;
    for (final v in venues) {
      if (venueId != null && v.venueId == venueId) {
        court = v;
        break;
      }
    }
    court ??= Court(
      id: (venueId ?? bookingId).toString(),
      apiId: venueId,
      name: (j['tenCoSo'] as String?) ?? 'Cơ sở',
      address: (j['diaChi'] as String?) ?? '',
      mapLink: (j['linkBanDo'] as String?)?.trim(),
      pricePerHour: 0,
    );

    final start = parseHm((j['gioBatDau'] ?? '00:00').toString());
    final end = parseHm((j['gioKetThuc'] ?? '00:00').toString());
    final date =
        DateTime.tryParse((j['ngay'] ?? '').toString().split('T').first) ??
        DateTime.now();

    final apiStatus = (j['trangThai'] ?? j['trangThaiDatSan'] ?? '').toString();
    final apiPay = (j['trangThaiThanhToan'] ?? '').toString();
    final source = (j['nguon'] ?? 'app').toString();

    // Nhãn thanh toán theo ThanhToan.TrangThai của backend. Đơn không có dòng
    // ThanhToan (dữ liệu mẫu, đơn chủ sân tạo) suy ra từ trạng thái đơn.
    final String paymentStatus;
    switch (apiPay) {
      case 'success':
        paymentStatus = 'Đã thanh toán';
        break;
      case 'pending':
        paymentStatus = 'Chờ thanh toán';
        break;
      case 'confirming':
        paymentStatus = 'Chờ xác nhận'; // khách đã gửi ảnh, đợi chủ sân
        break;
      case 'failed':
      case 'expired':
      case 'late_payment':
        paymentStatus = 'Thanh toán thất bại';
        break;
      default:
        if (source == 'owner') {
          paymentStatus = 'Thanh toán tại sân';
        } else if (apiStatus == 'confirmed' || apiStatus == 'completed') {
          // Đơn app chỉ lên confirmed/completed khi đã thanh toán thành công.
          paymentStatus = 'Đã thanh toán';
        } else if (apiStatus == 'cancelled' || apiStatus == 'expired') {
          paymentStatus = 'Chưa thanh toán';
        } else {
          paymentStatus = 'Chờ thanh toán';
        }
    }
    final paid = paymentStatus == 'Đã thanh toán';

    final String status;
    switch (apiStatus) {
      case 'cancelled':
      case 'expired':
        status = 'Đã hủy';
        break;
      case 'completed':
        status = 'Đã hoàn thành';
        break;
      case 'confirmed':
        status = 'Đã xác nhận';
        break;
      default:
        status = paid ? 'Đã xác nhận' : 'Chờ xác nhận';
    }

    // Chỉ có dữ liệu giao dịch khi thật sự có dòng ThanhToan thành công.
    final bankCode = _asText(j['maGiaoDichNganHang']);

    // Trạng thái hiển thị do backend tính (`trangThaiHienThi`, `nhanTrangThai`, `nhomTrangThai`).
    // Backend cũ chưa trả → dự phòng suy từ 3 cột gốc, cùng bảng với backend.
    final refund = (j['trangThaiHoanTien'] ?? 'none').toString();
    final rejectReason = _asText(j['lyDoTuChoi']);
    final backendCode = _asText(j['trangThaiHienThi']);
    final backendLabel = _asText(j['nhanTrangThai']);
    final backendGroup = _asText(j['nhomTrangThai']);
    // G11.F2: ai hủy + lý do hủy (backend tính; backend cũ chưa trả thì null).
    final nguoiHuy = _asText(j['nguoiHuy']);
    final lyDoHuy = _asText(j['lyDoHuy']);
    final fallbackCode = Booking.deriveDisplayCode(
      apiStatus: apiStatus,
      apiPayment: apiPay,
      refund: refund,
      rejectReason: rejectReason,
      nguoiHuy: nguoiHuy,
      lyDoHuy: lyDoHuy,
    );
    final fallback = Booking.displayFallback[fallbackCode]!;
    final displayStatus = backendCode ?? fallbackCode;
    final statusLabel = Booking.labelFor(displayStatus, backendLabel ?? fallback.label);
    final statusGroup = backendGroup ?? fallback.group;

    return Booking(
      id: (j['maDon'] ?? 'DS$bookingId').toString(),
      court: court,
      date: DateUtils.dateOnly(date),
      timeSlot: toApiTime(start),
      durationMinutes: end > start ? end - start : 0,
      totalPrice: _asInt(j['tongTien'] ?? j['soTien']) ?? 0,
      status: status,
      paymentStatus: paymentStatus,
      paymentMethod: source == 'owner' ? 'Tại sân' : 'Chuyển khoản QR',
      transactionId: bankCode,
      paidAt: paid ? _asDateTime(j['ngayThanhToan']) : null,
      transferContent: _asText(j['noiDungChuyenKhoan']),
      source: source,
      refundStatus: refund,
      refundAmount: _asInt(j['soTienHoan']) ?? 0,
      apiId: bookingId,
      courtName: j['tenSan'] as String?,
      contactName: j['tenKhach'] as String?,
      contactPhone: (j['soDienThoaiLienHe'] ?? j['soDienThoai']) as String?,
      canReview: j['coTheDanhGia'] == true,
      reviewed: j['daDanhGia'] == true,
      reviewStars: _asInt(j['soSaoDanhGia']),
      reviewBookingId: _asInt(j['maDatSanDanhGia']),
      reviewContent: _asText(j['noiDungDanhGia']),
      canEditReview: j['coTheSuaDanhGia'] == true,
      displayStatus: displayStatus,
      statusLabel: statusLabel,
      statusGroup: statusGroup,
      rejectReason: rejectReason,
      canComplain: j['coTheKhieuNai'] == true,
      complained: j['daKhieuNai'] == true,
      slowReview: j['chamDuyet'] == true,
      canCheckIn: j['coTheCheckIn'] == true,
      inCheckInWindow: j['trongCuaSoCheckIn'] == true,
      checkedInAt: _asDateTime(j['thoiDiemCheckIn']),
      noShow: j['khongDenSan'] == true,
      noShowNote: _asText(j['ghiChuKhongDenSan']),
      refundId: _asInt(j['maHoanTien']),
      refundDetail: _asText(j['trangThaiHoanTienChiTiet']),
      refundProofUrl: _asText(j['anhChungTuHoanUrl']),
      refundDeadline: _asDateTime(j['hanHoan']),
      canComplainRefund: j['coTheKhieuNaiHoan'] == true,
      complainedRefund: j['daKhieuNaiHoan'] == true,
      refundComplainFrom: _asDateTime(j['choKhieuNaiHoanDen']),
      movedFromCourt: _asText(j['tenSanCu']),
      canRejectCourtMove: j['coTheTuChoiChuyenSan'] == true,
      canAcceptCourtMove: j['coTheDongYChuyenSan'] == true,
      acceptedCourtMove: j['daDongYChuyenSan'] == true,
      movedCourt: j['daChuyenSan'] == true,
      refundWindowLabel: _asText(j['hanHoanChu']),
      refundType: _asText(j['loaiHoanTien']),
      refundDeadlineMinutes: _asInt(j['hanHoanPhut']),
      urgentBooking: j['datGap'] == true,
      confirmMinutes: _asInt(j['soPhutXacNhan']),
      mucHanDuyet: _asText(j['mucHanDuyet']),
      hanXacNhanEpochMs: _asInt(j['hanXacNhanEpochMs']),
      gioMayChuEpochMs: _asInt(j['gioMayChuEpochMs']),
      nguoiHuy: nguoiHuy,
      lyDoHuy: lyDoHuy,
      ngayTao: _asDateTime(j['ngayTao']),
      canComplainRejected: j['coTheKhieuNaiTuChoi'] == true,
      complainedRejected: j['daKhieuNaiTuChoi'] == true,
      canComplainOverdue: j['coTheKhieuNaiChamDuyet'] == true,
      amountToRefund: _asInt(j['soTienPhaiHoan']),
      refundDeclineReason: _asText(j['lyDoTuChoiHoan']),
      paymentRejectReason: _asText(j['lyDoTuChoiThanhToan']) ?? Booking.rejectReasonFromCancel(lyDoHuy),
      ownerPhone: _asText(j['soDienThoaiChuSan']),
      ownerPhone2: _asText(j['soDienThoaiPhuChuSan']),
    );
  }

  static String? _asText(dynamic v) {
    final text = v?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  /// BE trả "yyyy-MM-dd HH:mm:ss" (giờ Việt Nam, không múi giờ) hoặc ISO.
  static DateTime? _asDateTime(dynamic v) {
    final text = _asText(v);
    return text == null ? null : DateTime.tryParse(text);
  }

  static int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString().split('.').first);
  }

  /// Huỷ đơn. Đơn đã trả: backend tính tiền hoàn theo chính sách (trên 24h 100%, 12–24h 50%,
  /// <12h không hoàn) và gửi yêu cầu hoàn tiền cho chủ sân; chủ sân tự chuyển khoản hoàn lại.
  /// Xem trước tiền hoàn nếu huỷ ngay bây giờ (không ghi DB) — để cảnh báo trước khi khách xác nhận.
  static Future<CancelPreview> previewCancel(int bookingId) async {
    final data = await ApiClient.get('/khach/dat-san/$bookingId/huy-xem-truoc');
    if (data is Map) return CancelPreview.fromJson(data.cast<String, dynamic>());
    return const CancelPreview();
  }

  /// Huỷ đơn. Đơn được hoàn tiền thì BẮT BUỘC [refundAccount] (ngân hàng, số tài khoản, tên chủ tài khoản).
  static Future<CancelResult> cancelBooking(int bookingId, {RefundAccountInput? refundAccount}) async {
    final data = await ApiClient.post(
      '/khach/dat-san/$bookingId/huy',
      body: refundAccount == null
          ? null
          : {
              'taiKhoanHoan': {
                'maNganHang': refundAccount.bank.code,
                'soTaiKhoan': refundAccount.accountNumber.replaceAll(RegExp(r'[\s-]'), ''),
                'chuTaiKhoan': refundAccount.holderName.trim(),
              },
            },
    );
    if (data is Map) return CancelResult.fromJson(data.cast<String, dynamic>());
    return const CancelResult();
  }

  /// Khách TỪ CHỐI việc chủ sân chuyển sân (`POST /khach/dat-san/:maDatSan/tu-choi-chuyen-san`, G9.E6): huỷ MỌI buổi
  /// đã bị chuyển (còn hiệu lực, chưa tới giờ) của đợt + hoàn 100% ngay (hạn 30'), KHÔNG áp chính sách 24h/12h và
  /// không cần TK nhận hoàn (khách bổ sung sau). Cùng shape với [CancelResult].
  /// Lỗi 409: `BOOKING_NOT_MOVED` | `BOOKING_STARTED` | `PAYMENT_CONFIRMING` | `REFUND_PENDING` | `PARTIAL_CANCEL_UNPAID`.
  static Future<CancelResult> rejectCourtMove(int bookingId) async {
    final data = await ApiClient.post('/khach/dat-san/$bookingId/tu-choi-chuyen-san');
    if (data is Map) return CancelResult.fromJson(data.cast<String, dynamic>());
    return const CancelResult();
  }

  /// Khách ĐỒNG Ý việc chủ sân chuyển sân (`POST /khach/dat-san/:maDatSan/dong-y-chuyen-san`, G9.H): ghi nhận cho cả đợt,
  /// sau đó không từ chối được nữa. Lỗi 409: `BOOKING_NOT_MOVED` | `BOOKING_STARTED` | `MOVE_ALREADY_ACCEPTED`.
  static Future<void> acceptCourtMove(int bookingId) async {
    await ApiClient.post('/khach/dat-san/$bookingId/dong-y-chuyen-san');
  }

  // HOÀN TIỀN (G4.7) — chủ sân tự chuyển khoản hoàn + gửi ẢNH chứng từ; app chỉ nhập TK nhận và xác nhận đã nhận / chưa nhận.

  /// Danh sách ngân hàng cho ô chọn; lỗi/rỗng → danh sách dự phòng để khách vẫn nhập được.
  static Future<List<BankOption>> fetchBanks() async {
    try {
      final data = await ApiClient.get('/tai-khoan/ngan-hang');
      final raw = data is List
          ? data
          : (data is Map ? (data['danhSach'] ?? data['cacNganHang'] ?? const []) : const []);
      final banks = <BankOption>[
        for (final item in raw as List)
          if (item is Map) ?BankOption.tryFromJson(item.cast<String, dynamic>()),
      ];
      return banks.isEmpty ? BankOption.fallback : banks;
    } catch (_) {
      return BankOption.fallback;
    }
  }

  /// Nhập/sửa tài khoản nhận hoàn (`PUT /khach/dat-san/:id/tai-khoan-hoan-tien`). Không bắt buộc:
  /// khách không nhập thì chủ sân gọi SĐT. 404 nếu khoản hoàn không còn ở `waiting_info`/`processing`.
  static Future<void> updateRefundAccount(
    int bookingId, {
    required BankOption bank,
    required String accountNumber,
    required String holderName,
  }) async {
    await ApiClient.put(
      '/khach/dat-san/$bookingId/tai-khoan-hoan-tien',
      body: {
        'tenNganHang': bank.name,
        'maNganHang': bank.code,
        'soTaiKhoan': accountNumber.replaceAll(RegExp(r'[\s-]'), ''),
        'chuTaiKhoan': holderName.trim(),
      },
    );
  }
}
