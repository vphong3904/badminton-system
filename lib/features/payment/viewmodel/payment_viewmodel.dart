import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/realtime_reloader.dart';
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/time/server_clock.dart';
import 'package:badminton_app/core/utils/confirm_deadline.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/payment/data/payment_repository.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/model/payment_model.dart';
import 'package:badminton_app/shared/model/booking_model.dart';
import 'package:badminton_app/shared/model/booking_payment_update.dart';

/// State + logic của màn thanh toán: tải hóa đơn (`hoa-don-nhap`), đếm ngược giữ chỗ / hạn chủ sân duyệt theo giờ máy chủ
/// ([ServerClock]), poll 5 giây, nghe realtime, chọn + gửi ảnh chuyển khoản, hủy đơn chưa thanh toán, lưu ảnh QR.
/// Không giữ context của giao diện; hộp thoại, SnackBar, điều hướng do View làm theo kết quả trả về.
///
/// Gọi [start] sau khi tạo; View chuyển sự kiện `resumed` của app vào [onAppResumed].
class PaymentViewModel extends SafeChangeNotifier {
  PaymentViewModel({
    required this.booking,
    this.onPaymentUpdate,
    PaymentRepository? repository,
  }) : _repo = repository ?? const PaymentRepository();

  static const Duration pollInterval = Duration(seconds: 5);

  final Booking booking;

  /// Cập nhật trạng thái thanh toán của lịch đặt trong danh sách (do `main.dart` cấp).
  final BookingPaymentUpdate? onPaymentUpdate;
  final PaymentRepository _repo;

  Invoice? _invoice;
  bool _loading = true;
  String? _error;

  /// Lỗi kết nối khi tải hóa đơn lần đầu (G11.I12): thẻ lỗi + Thử lại + banner đỏ đáy.
  NetworkErrorKind? _netKind;
  bool _refreshing = false;
  bool _checking = false; // đang bấm "Kiểm tra thanh toán" / đang gửi ảnh
  bool _cancelling = false; // đang gửi yêu cầu hủy đặt sân
  bool _savingQr = false;

  // Ảnh chuyển khoản khách vừa chọn (chưa gửi).
  ProofImage? _picked;
  bool _missingImage = false; // bấm gửi mà chưa chọn ảnh → viền đỏ

  // Vừa gửi khiếu nại trong phiên mở màn này (khóa nút ngay, không chờ tải lại hóa đơn). Cờ từ máy chủ: [canFileComplaint].
  late bool _complained = booking.isComplaintSent;
  // G11.F5: khách vừa tự hủy đơn trên màn này → không thoát màn, hiện banner "Bạn đã hủy lịch đặt" ngay.
  bool _cancelledByMe = false;

  int _remaining = 0;
  // Chỉ dùng khi `isAwaitingOwner`: giây còn lại để chủ sân xác nhận.
  // G11.J8.3: đơn đặt sân tính từ `hanXacNhanEpochMs` theo giờ máy chủ (ServerClock), không trừ dần theo đồng hồ máy;
  // luôn ≥ 0. Thiếu epoch (BE cũ) thì dùng `conLaiXacNhanGiay` và trừ dần như trước.
  int? _confirmRemaining;
  // G11.J8.4: đã gọi tải lại khi đếm về 0 (mỗi lần về 0 chỉ gọi một lần; các lần sau do poll 5 giây lo).
  bool _overdueReloaded = false;
  bool _reportedFinalState = false;
  bool _started = false;

  Timer? _tick;
  Timer? _poll;
  // G11.F6: nhận realtime `dat-san`/`khieu-nai` (chủ sân từ chối, Admin xử lý...) → tải lại hóa đơn.
  RealtimeReloader? _realtime;
  // G11.J8.5: job tự hủy quá hạn duyệt chỉ phát `dat-san:cap-nhat` (không qua `du-lieu:doi`) → nghe riêng, lọc theo đơn này.
  StreamSubscription<dynamic>? _datSanSub;

  // ---- Trạng thái cho View ----

  Invoice? get invoice => _invoice;
  bool get loading => _loading;
  String? get error => _error;
  NetworkErrorKind? get netKind => _netKind;
  bool get checking => _checking;
  bool get cancelling => _cancelling;
  bool get savingQr => _savingQr;
  bool get cancelledByMe => _cancelledByMe;
  bool get missingImage => _missingImage;
  Uint8List? get pickedBytes => _picked?.bytes;
  bool get hasPickedImage => _picked != null;
  int? get confirmRemaining => _confirmRemaining;

  /// Mã đặt sân dùng gọi API (null: đơn chưa được ghi nhận).
  int? get targetId => booking.apiId;

  /// Đếm ngược giữ chỗ "mm:ss".
  String get holdCountdownText {
    final minutes = (_remaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_remaining % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// Đặt gấp: mức hạn duyệt `gap` (lúc gửi ảnh còn < 2 giờ tới giờ chơi → chủ sân chỉ có 15 phút).
  bool get isUrgent => (_invoice?.urgentBooking ?? false) || booking.urgentBooking;

  /// G11.J8.6: câu mô tả hạn duyệt theo `mucHanDuyet`/`soPhutXacNhan` (2 giờ | 30 phút | 15 phút), áp dụng cả 3 mức.
  String confirmNoticeFor(Invoice invoice) => ConfirmDeadline.notice(
        mucHanDuyet: invoice.mucHanDuyet ?? booking.mucHanDuyet,
        soPhutXacNhan: invoice.confirmMinutes ?? booking.confirmMinutes,
      );

  /// Còn khiếu nại được (form khiếu nại duy nhất)? Theo cờ máy chủ của hóa đơn; chưa có hóa đơn thì theo cờ lúc mở màn.
  bool get canFileComplaint {
    if (_complained) return false;
    final invoice = _invoice;
    if (invoice != null) return invoice.canComplain || invoice.canComplainRefund;
    return booking.canFileComplaint;
  }

  /// Câu banner đáy màn hình cho đơn đã hủy; null nếu đơn chưa hủy.
  String? get cancelBannerMessage {
    if (_cancelledByMe) return 'Bạn đã hủy lịch đặt';
    final invoice = _invoice;
    if (invoice == null) return null;
    final cancelled = invoice.isCancelled || (invoice.isExpired && invoice.paymentStatus != 'late_payment');
    if (!cancelled) return null;
    final code = invoice.displayStatus ?? (invoice.bookingStatus == 'expired' ? 'expired' : '');
    return Booking.cancelBannerMessage(displayStatus: code, nguoiHuy: invoice.nguoiHuy) ?? 'Đơn đã bị hủy';
  }

  /// Vừa đặt sân xong thì Back hỏi "thanh toán sau"; chỉ hỏi khi đơn còn mở (chưa hủy/hết hạn/đã trả).
  bool shouldAskBeforeLeave({required bool fromBooking}) =>
      fromBooking && cancelBannerMessage == null && (_invoice == null || _invoice!.isOpen);

  /// Số tiền chủ sân phải hoàn: đơn tự hủy (hóa đơn có `soTienPhaiHoan`) hoặc đơn bị chủ sân từ chối mà Admin đã chấp nhận
  /// khiếu nại (G11.K10: `cancelled_refund_pending`, số tiền lấy từ bản ghi Lịch đặt đang mở).
  int refundDueAmount(Invoice invoice) {
    if (invoice.displayStatus == 'auto_cancelled_overdue') return invoice.amountToRefund ?? 0;
    if (invoice.displayStatus == 'cancelled_refund_pending' && invoice.nguoiHuy == 'owner') {
      return booking.amountToRefund ?? booking.refundAmount;
    }
    return 0;
  }

  /// G11.J9: đơn "Đã tự động hủy" → hiện khối "Chủ sân phải hoàn 100% = <số tiền> trước <giờ>".
  /// Hóa đơn không trả trạng thái hoàn chi tiết nên ẩn khi bản ghi Lịch đặt (nếu có) cho biết khoản hoàn đã xong.
  bool showRefundDue(Invoice invoice) {
    if (refundDueAmount(invoice) <= 0) return false;
    final detail = booking.refundDetail;
    return detail != 'received' && detail != 'refunded';
  }

  // ---- Vòng đời ----

  /// Bật đồng hồ 1 giây, poll 5 giây, nghe realtime. Gọi một lần sau khi tạo.
  void start() {
    if (_started) return;
    _started = true;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _poll = Timer.periodic(pollInterval, (_) => refresh());
    _datSanSub = SocketService.instance.on('dat-san:cap-nhat').listen((raw) {
      if (isDisposed) return;
      if (raw is Map && !sameId(raw['maDatSan'], targetId)) return;
      refresh();
    });
    _realtime = RealtimeReloader(
      loai: const ['dat-san', 'khieu-nai'],
      onChange: () {
        if (!isDisposed) refresh();
      },
    );
  }

  /// G11.J8.5: quay lại app (đồng hồ đã chạy ngầm/bị chỉnh) → lấy lại hóa đơn + giờ máy chủ mới ngay.
  /// Nếu tải định kỳ đã dừng vì mất mạng thì bật lại (trừ khi đơn đã ở trạng thái cuối).
  void onAppResumed() {
    if (isDisposed) return;
    if (_poll == null && !_reportedFinalState) {
      _poll = Timer.periodic(pollInterval, (_) => refresh());
    }
    refresh();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    _realtime?.dispose();
    _datSanSub?.cancel();
    super.dispose();
  }

  // ---- Dữ liệu ----

  void _notifyPayment(String paymentStatus) {
    onPaymentUpdate?.call(booking, paymentStatus: paymentStatus, paymentMethod: 'Chuyển khoản QR');
  }

  /// Thử lại tải hóa đơn: vòng xoay hiện lại ngay.
  void retry() {
    _loading = true;
    _error = null;
    _netKind = null;
    safeNotify();
    refresh();
  }

  Future<void> refresh() async {
    final bookingId = targetId;
    if (bookingId == null) {
      _loading = false;
      _error =
          'Đơn đặt sân này chưa được ghi nhận nên chưa thể thanh toán. Bạn hãy quay lại và đặt sân lại nhé.';
      safeNotify();
      return;
    }
    if (_refreshing) return;
    _refreshing = true;

    try {
      final invoice = await _repo.fetchInvoice(bookingId);
      if (isDisposed) return;
      _invoice = invoice;
      _loading = false;
      _error = null;
      _netKind = null;
      // `conLaiGiay` = null khi đã gửi ảnh: không còn đếm ngược giữ chỗ.
      final seconds = invoice.remainingSeconds ?? 0;
      _remaining = seconds < 0 ? 0 : seconds;
      _confirmRemaining = _confirmSecondsLeft(invoice);
      if ((_confirmRemaining ?? 0) > 0) _overdueReloaded = false;
      safeNotify();
      _reportIfFinished(invoice);
    } on ApiException catch (error) {
      if (isDisposed) return;
      _loading = false;
      // Mất mạng: màn chỉ còn hiển thị dữ liệu đang có, DỪNG tải định kỳ (khách vào lại màn khi có mạng).
      if (error.isConnectionError) {
        _poll?.cancel();
        _poll = null;
      }
      // Lỗi nền khi đã có dữ liệu thì bỏ qua.
      if (_invoice == null) {
        if (error.isConnectionError) {
          _netKind = error.networkKind;
          _error = null;
        } else {
          _error = error.message;
        }
      }
      safeNotify();
    } catch (_) {
      if (isDisposed) return;
      _loading = false;
      if (_invoice == null) _error = 'Chưa tải được thông tin thanh toán. Vui lòng thử lại.';
      safeNotify();
    } finally {
      _refreshing = false;
    }
  }

  /// G11.J8.3: giây còn lại để chủ sân duyệt. Có `hanXacNhanEpochMs` thì tính theo giờ máy chủ; không thì dùng
  /// `conLaiXacNhanGiay` của BE (cắt ≥ 0).
  int? _confirmSecondsLeft(Invoice invoice) {
    if (invoice.hanXacNhanEpochMs != null) return ServerClock.secondsUntil(invoice.hanXacNhanEpochMs);
    final left = invoice.confirmRemainingSeconds;
    return left == null ? null : (left < 0 ? 0 : left);
  }

  void _onTick() {
    final invoice = _invoice;
    if (isDisposed || invoice == null || !invoice.isOpen) return;
    if (invoice.isAwaitingOwner) {
      // Đã gửi ảnh: không đếm giữ chỗ, chỉ đếm hạn chủ sân duyệt.
      final current = _confirmRemaining;
      if (current == null) return;
      final next = invoice.hanXacNhanEpochMs != null
          ? (ServerClock.secondsUntil(invoice.hanXacNhanEpochMs) ?? 0)
          : (current > 0 ? current - 1 : 0);
      if (next != current) {
        _confirmRemaining = next;
        safeNotify();
      }
      // G11.J8.4: về 0 → chỉ tải lại từ máy chủ, KHÔNG tự đổi trạng thái ở app.
      if (next == 0 && !_overdueReloaded) {
        _overdueReloaded = true;
        refresh();
      }
      return;
    }
    if (_remaining > 0) {
      _remaining -= 1;
      safeNotify();
      if (_remaining == 0) refresh(); // để backend chốt hết hạn
    }
  }

  /// Báo trạng thái cuối (đã thanh toán / hết hạn) cho danh sách lịch đặt và dừng các bộ đếm.
  void _reportIfFinished(Invoice invoice) {
    if (invoice.isOpen || _reportedFinalState) return;
    _reportedFinalState = true;
    _tick?.cancel();
    // G11.J9: đơn tự hủy do chủ sân không duyệt kịp (`late_payment` ở bảng thanh toán) KHÔNG phải "Thanh toán thất bại";
    // danh sách Lịch đặt tự tải lại từ máy chủ nên không cập nhật tạm ở đây.
    if (invoice.displayStatus == 'auto_cancelled_overdue' || invoice.displayStatus == 'auto_cancelled_refund_declined') {
      _poll?.cancel();
      return;
    }
    _poll?.cancel();

    // Giờ thanh toán do backend ghi khi chủ sân xác nhận;
    // danh sách lịch đặt tải lại sau khi thanh toán để lấy đúng giá trị.
    if (invoice.isPaid) {
      _notifyPayment('Đã thanh toán');
    } else if (invoice.isExpired) {
      _notifyPayment('Thanh toán thất bại');
    }
  }

  // ---- Hành động ----

  /// Chọn ảnh chụp màn hình chuyển khoản (PNG/JPG, tối đa 5MB).
  Future<ProofPickStatus> pickImage() async {
    final result = await _repo.pickProofImage();
    if (isDisposed) return ProofPickStatus.cancelled;
    if (result.status == ProofPickStatus.picked) {
      _picked = result.image;
      _missingImage = false;
      safeNotify();
    }
    return result.status;
  }

  void clearImage() {
    _picked = null;
    safeNotify();
  }

  /// Nút "Kiểm tra thanh toán":
  ///  - chưa gửi ảnh: bắt buộc có ảnh, gửi lên cùng đơn → trạng thái "đợi xác nhận";
  ///  - đã gửi ảnh (đợi chủ sân): làm mới trạng thái (hoặc gửi ảnh mới nếu vừa chọn lại).
  Future<PaymentCheckResult> checkPayment() async {
    final invoice = _invoice;
    final bookingId = targetId;
    if (invoice == null || !invoice.isOpen || _checking || bookingId == null) {
      return const PaymentCheckResult(PaymentCheckStatus.ignored);
    }

    final image = _picked;
    if (image == null && !invoice.isAwaitingOwner) {
      _missingImage = true;
      safeNotify();
      return const PaymentCheckResult(PaymentCheckStatus.missingImage);
    }

    _checking = true;
    safeNotify();
    var sent = false;
    PaymentCheckResult? failure;
    if (image != null) {
      try {
        await _repo.uploadProof(bookingId, image);
        sent = true;
        _picked = null;
        _notifyPayment('Chờ xác nhận');
      } on ApiException catch (error) {
        if (error.code == 'PROOF_LIMIT') {
          // 409: đã đủ số ảnh tối đa, thôi gửi thêm và làm mới danh sách ảnh.
          _picked = null;
          failure = PaymentCheckResult(PaymentCheckStatus.uploadLimit, message: error.message);
        } else if (error.isConnectionError) {
          // Giữ nguyên ảnh đã chọn (`_picked` chỉ xóa khi gửi thành công); Thử lại gửi lại đúng ảnh đó.
          failure = PaymentCheckResult(PaymentCheckStatus.connectionError, error: error);
        } else {
          failure = PaymentCheckResult(PaymentCheckStatus.uploadFailed, message: error.message);
        }
      } catch (error) {
        debugPrint('Gửi ảnh chuyển khoản lỗi: $error');
        failure = const PaymentCheckResult(
          PaymentCheckStatus.uploadFailed,
          message: 'Chưa gửi được ảnh. Bạn hãy thử gửi lại nhé.',
        );
      }
    }
    await refresh();
    if (isDisposed) return const PaymentCheckResult(PaymentCheckStatus.ignored);
    _checking = false;
    safeNotify();

    final latest = _invoice;
    if (sent) {
      return PaymentCheckResult(
        PaymentCheckStatus.sent,
        confirmNotice: latest == null ? '' : confirmNoticeFor(latest),
      );
    }
    if (failure != null) return failure;
    if (image == null && latest != null && latest.isOpen) {
      return const PaymentCheckResult(PaymentCheckStatus.stillWaiting);
    }
    return const PaymentCheckResult(PaymentCheckStatus.refreshed);
  }

  /// Có thể bắt đầu luồng hủy (đã có mã đơn và chưa đang hủy)? View kiểm trước khi hỏi xác nhận.
  bool get canStartCancel => targetId != null && !_cancelling;

  /// "Hủy đặt sân" (G1.5): hủy CẢ NHÓM đặt (mọi sân/khung giờ cùng một QR) khi khách chưa gửi ảnh chuyển khoản.
  /// Backend hủy mọi đơn con theo `MaNhomDat` và nhả slot; app không tự tính gì. View hỏi "Có/Không" TRƯỚC khi gọi.
  ///
  /// G11.F5 (UC-04): thành công thì KHÔNG thoát màn mà hiện banner đỏ "Bạn đã hủy lịch đặt"
  /// (đơn tải lại có `nguoiHuy` → mở lại vẫn đúng banner).
  Future<PaymentCancelResult> cancelBooking() async {
    final bookingId = targetId;
    if (bookingId == null || _cancelling) return const PaymentCancelResult(PaymentCancelStatus.ignored);

    _cancelling = true;
    safeNotify();
    try {
      await _repo.cancelUnpaidBooking(bookingId);
      if (isDisposed) return const PaymentCancelResult(PaymentCancelStatus.ignored);
      _tick?.cancel();
      _poll?.cancel();
      _reportedFinalState = true;
      _notifyPayment('Chưa thanh toán');
      _cancelling = false;
      _cancelledByMe = true;
      safeNotify();
      refresh(); // lấy `nguoiHuy`/`lyDoHuy` thật từ backend
      return const PaymentCancelResult(PaymentCancelStatus.cancelled);
    } on ApiException catch (error) {
      if (isDisposed) return const PaymentCancelResult(PaymentCancelStatus.ignored);
      _cancelling = false;
      safeNotify();
      if (error.code == 'PAYMENT_CONFIRMING') {
        // 409: khách vừa gửi ảnh (hoặc gửi từ máy khác) → không tự hủy được, mời liên hệ chủ sân.
        final detail = error.data;
        return PaymentCancelResult(
          PaymentCancelStatus.paymentConfirming,
          ownerPhone: detail?['soDienThoaiChuSan']?.toString() ?? _invoice?.ownerPhone,
          ownerPhone2: detail?['soDienThoaiPhuChuSan']?.toString() ?? _invoice?.ownerPhone2,
        );
      }
      if (error.isConnectionError) {
        return PaymentCancelResult(PaymentCancelStatus.connectionError, error: error);
      }
      return PaymentCancelResult(PaymentCancelStatus.failed, message: error.message);
    } catch (_) {
      if (isDisposed) return const PaymentCancelResult(PaymentCancelStatus.ignored);
      _cancelling = false;
      safeNotify();
      return const PaymentCancelResult(PaymentCancelStatus.unexpected);
    }
  }

  /// Nút "Tải QR": lưu ảnh QR thẳng vào thư viện ảnh của máy (không mở trình duyệt).
  Future<QrSaveStatus> downloadQr({String? payload, String? url}) async {
    if (_savingQr) return QrSaveStatus.ignored;
    _savingQr = true;
    safeNotify();
    try {
      final code = _invoice?.orderCode ?? DateTime.now().millisecondsSinceEpoch.toString();
      return await _repo.saveQr(payload: payload, url: url, code: code);
    } finally {
      if (!isDisposed) {
        _savingQr = false;
        safeNotify();
      }
    }
  }

  /// Khách vừa gửi khiếu nại thành công: khóa nút ngay rồi tải lại để lấy cờ khiếu nại từ máy chủ (G11.K9).
  void markComplained() {
    _complained = true;
    safeNotify();
    refresh();
  }
}
