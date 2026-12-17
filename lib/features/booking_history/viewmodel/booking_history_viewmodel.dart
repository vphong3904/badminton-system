import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/realtime_reloader.dart';
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/router/app_navigation.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/booking_history/data/booking_history_repository.dart';
import 'package:badminton_app/features/booking_history/model/booking_history_model.dart';
import 'package:badminton_app/features/booking_history/model/refund_model.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// State + logic của Lịch đặt (R12.1). **Một instance dùng chung** do `AppShell` tạo: giữ danh sách `tat_ca`
/// (đếm đơn chờ thanh toán, đồng bộ), tải từ máy chủ, cập nhật cục bộ sau đặt/thanh toán/hủy, nghe realtime;
/// các bộ lọc khác tải riêng theo `loc` (backend lọc + sắp, app không sắp lại), đơn đang chờ mở từ thông báo
/// ([AppNavigation]), hủy đơn / chuyển sân / xóa đánh giá. Không giữ context; hộp thoại, SnackBar, điều hướng
/// do View làm theo kết quả (thông báo lỗi nghiệp vụ khi tải đi qua [onNotice]).
class BookingHistoryViewModel extends SafeChangeNotifier {
  /// [courts]: danh sách cơ sở hiện có (do feature venue giữ) để gắn thông tin sân vào đơn.
  BookingHistoryViewModel({
    required List<Court> Function() courts,
    BookingHistoryRepository? repository,
  })  : _courtsOf = courts,
        _repo = repository ?? BookingHistoryRepository.instance;

  final BookingHistoryRepository _repo;
  final List<Court> Function() _courtsOf;

  /// Lỗi nghiệp vụ khi tải (vd 403) hoặc lỗi lạ: View hiện SnackBar.
  void Function(String message)? onNotice;

  // DANH SÁCH `tat_ca`

  List<Booking> _bookings = <Booking>[];

  /// Đang tải Lịch đặt (G11.I10): màn Lịch đặt hiện vòng xoay ngay khi vào tab / bấm Thử lại.
  bool _loading = false;

  /// Lần tải gần nhất lỗi kết nối: màn Lịch đặt phải ẨN [bookings] đang giữ trong bộ nhớ (đơn đặt
  /// bắt buộc online, không hiện dữ liệu cũ) và hiện thẻ lỗi + Thử lại + banner đỏ đáy.
  bool _loadFailed = false;

  /// Loại lỗi kết nối của lần tải gần nhất (null khi không lỗi).
  NetworkErrorKind? _networkKind;

  /// Số thứ tự lần tải: chỉ kết quả của lần tải mới nhất mới được áp dụng.
  int _loadSeq = 0;

  List<Booking> get bookings => _bookings;
  bool get loading => _loading;
  bool get loadFailed => _loadFailed;
  NetworkErrorKind? get networkKind => _networkKind;

  /// Số đơn chưa hủy đang chờ thanh toán; tải lỗi kết nối thì không hiện số liệu đơn cũ trong bộ nhớ (G11.I10).
  int get pendingPaymentCount => _loadFailed
      ? 0
      : _bookings.where((b) => !b.isCancelled && b.paymentStatus == 'Chờ thanh toán').length;

  // TRẠNG THÁI LỌC

  String _currentLoc = BookingHistoryFilter.all;

  /// Cache theo filter (trừ `tat_ca`: dùng [bookings], G11.G5).
  final Map<String, List<Booking>> _filterCache = {};
  final Set<String> _filterLoading = {};
  final Map<String, ApiException> _filterError = {};

  /// Đang kéo xuống làm mới: để `RefreshIndicator` xoay, không phủ vòng xoay giữa màn (G11.I10).
  bool _pulling = false;

  /// Đang tải lại ngầm sau một thao tác (hủy, thanh toán...): không nháy vòng xoay giữa màn.
  bool _quiet = false;

  DateTime? _lastZeroReloadAt;

  String get currentLoc => _currentLoc;

  bool get pulling => _pulling;
  bool get quiet => _quiet;

  // TẢI `tat_ca` TỪ MÁY CHỦ

  /// Lịch đặt BẮT BUỘC có mạng (G11.I10, NGHIEP_VU_G11 §12): luôn gọi API, KHÔNG ghi bản lưu nào.
  ///
  /// - Mặc định (vào tab, kéo làm mới, Thử lại, đăng nhập): bật [loading] ngay; lỗi kết nối →
  ///   [loadFailed] để màn Lịch đặt ẩn danh sách cũ và hiện thẻ lỗi + banner đỏ đáy.
  /// - [background] = true (realtime, thông báo mới, quay lại từ đặt/thanh toán): chỉ cập nhật khi
  ///   thành công, không đổi trạng thái tải, lỗi thì bỏ qua (lần tải thấy được sẽ báo lỗi).
  Future<void> loadMyBookings({bool background = false}) async {
    if (isDisposed || !CurrentSession.isLoggedIn || !ApiClient.hasToken) return;

    final seq = background ? _loadSeq : ++_loadSeq;
    if (!background) {
      final wasLoading = _loading;
      _loading = true;
      // Vừa BẮT ĐẦU tải lại (vào tab, kéo làm mới, Thử lại) → bỏ danh sách các filter khác (đã cũ)
      // và tải lại filter đang xem (G11.I10: không hiện danh sách cũ khi lỗi).
      if (!wasLoading) {
        final loc = _currentLoc;
        _filterCache.removeWhere((key, _) => key != loc);
        if (loc != BookingHistoryFilter.all && !_quiet && !_pulling) _filterCache.remove(loc);
        safeNotify();
        if (loc != BookingHistoryFilter.all) ensureFilterLoaded(loc, force: true);
      } else {
        safeNotify();
      }
    }

    try {
      final list = await _repo.fetchMyBookings(_courtsOf());

      if (isDisposed || seq != _loadSeq) return;

      final wasLoading = _loading;
      _bookings = list;
      _loading = false;
      _loadFailed = false;
      _networkKind = null;
      if (!wasLoading) {
        // Danh sách đổi do tải ngầm (realtime, thông báo mới) → làm tươi filter đang xem, bỏ các filter khác.
        final loc = _currentLoc;
        _filterCache.removeWhere((key, _) => key != loc);
        safeNotify();
        if (loc != BookingHistoryFilter.all) ensureFilterLoaded(loc, force: true);
      } else {
        safeNotify();
      }
    } on ApiException catch (error) {
      if (isDisposed || seq != _loadSeq || background) return;

      if (error.isConnectionError) {
        _loading = false;
        _loadFailed = true;
        _networkKind = error.networkKind;
        safeNotify();
        return;
      }

      // Lỗi nghiệp vụ (vd 403): View hiện SnackBar như cũ.
      _loading = false;
      safeNotify();
      onNotice?.call(error.message);
    } catch (_) {
      if (isDisposed || seq != _loadSeq || background) return;

      _loading = false;
      safeNotify();
      onNotice?.call('Không tải được lịch đặt sân.');
    }
  }

  // CẬP NHẬT CỤC BỘ (sau đặt / thanh toán / hủy)

  /// Thêm đơn vừa đặt vào đầu danh sách.
  void addBooking(Booking booking) {
    if (isDisposed) return;
    _bookings.insert(0, booking);
    safeNotify();
    debugPrint('Đã tạo lịch đặt: ${booking.id} · ${booking.court.name} · ${booking.totalPrice} · ${booking.paymentStatus}');
  }

  /// Ghi nhận kết quả thanh toán lên đơn đang giữ.
  void updatePayment(
    Booking booking, {
    required String paymentStatus,
    required String paymentMethod,
    String? transactionId,
    DateTime? paidAt,
  }) {
    final index = _bookings.indexWhere((item) => item.id == booking.id);
    if (index == -1) {
      debugPrint('Không tìm thấy lịch đặt: ${booking.id}');
      return;
    }

    final current = _bookings[index];

    // Không cập nhật giao dịch đã hủy.
    if (current.status == 'Đã hủy') return;

    // Không ghi nhận thanh toán lặp.
    if (current.paymentStatus == 'Đã thanh toán') return;

    _bookings[index] = current.copyWith(
      paymentStatus: paymentStatus,
      paymentMethod: paymentMethod,
      transactionId: transactionId,
      paidAt: paidAt,

      // Chỉ xác nhận lịch khi có kết quả thanh toán thành công.
      status: paymentStatus == 'Đã thanh toán' ? 'Đã xác nhận' : current.status,
    );
    safeNotify();
    debugPrint('Cập nhật thanh toán: ${booking.id} · $paymentStatus · $paymentMethod · $transactionId');
  }

  /// Đánh dấu đơn đã hủy trong danh sách đang giữ (sau khi API hủy thành công; khác [cancelBooking] gọi API).
  void markCancelled(Booking booking) {
    final index = _bookings.indexWhere((item) => item.id == booking.id);
    if (index == -1) return;

    final current = _bookings[index];
    if (current.status == 'Đã hủy') return;

    _bookings[index] = current.copyWith(status: 'Đã hủy');
    safeNotify();
    debugPrint('Đã hủy lịch đặt: ${booking.id}');
  }

  /// Đăng xuất / phiên hết hạn: bỏ mọi đơn và trạng thái tải.
  void reset() {
    _loadSeq++; // kết quả tải đang bay (của tài khoản cũ) bị bỏ
    _bookings = <Booking>[];
    _loading = false;
    _loadFailed = false;
    _networkKind = null;
    _filterCache.clear();
    _filterLoading.clear();
    _filterError.clear();
    _currentLoc = BookingHistoryFilter.all;
    safeNotify();
  }

  // REALTIME

  StreamSubscription<dynamic>? _bookingRealtimeSub;
  RealtimeReloader? _bookingsReloader;

  /// Bật nghe realtime (gọi một lần khi `AppShell` dựng):
  /// - G8.11: `dat-san:cap-nhat` → cập nhật lịch đặt ngay cả khi thông báo không được phát kèm.
  /// - `du-lieu:doi` (đặt/hủy/hoàn tiền/khiếu nại) → tải lại ngầm.
  void startRealtime() {
    _bookingRealtimeSub ??= SocketService.instance.on('dat-san:cap-nhat').listen((_) {
      if (!isDisposed && CurrentSession.isLoggedIn) loadMyBookings(background: true);
    });
    _bookingsReloader ??= RealtimeReloader(
      loai: const ['dat-san', 'hoan-tien', 'khieu-nai'],
      onChange: () {
        if (!isDisposed && CurrentSession.isLoggedIn) loadMyBookings(background: true);
      },
    );
  }

  void stopRealtime() {
    _bookingRealtimeSub?.cancel();
    _bookingRealtimeSub = null;
    _bookingsReloader?.dispose();
    _bookingsReloader = null;
  }

  @override
  void dispose() {
    stopRealtime();
    super.dispose();
  }

  // DANH SÁCH THEO TAB

  List<Booking> bookingsFor(String loc) =>
      loc == BookingHistoryFilter.all ? _bookings : (_filterCache[loc] ?? const <Booking>[]);

  /// Trạng thái vẽ danh sách của tab [loc]. Lịch đặt bắt buộc online (G11.I10): lỗi thì ẨN hết đơn đang giữ.
  HistoryListPhase phaseFor(String loc) {
    if (loc == BookingHistoryFilter.all) {
      if (_loadFailed) return _loading ? HistoryListPhase.loading : HistoryListPhase.error;
      if (_loading && !_pulling && !_quiet) return HistoryListPhase.loading;
      return HistoryListPhase.ready;
    }
    final loading = _filterLoading.contains(loc);
    final cached = _filterCache.containsKey(loc);
    // Chưa có dữ liệu mới → vòng xoay ngay; đang tải lại (không phải kéo/ngầm) cũng phủ vòng xoay.
    if (loading && (!cached || (!_pulling && !_quiet))) return HistoryListPhase.loading;
    if (!cached) return _filterError[loc] == null ? HistoryListPhase.loading : HistoryListPhase.error;
    return HistoryListPhase.ready;
  }

  /// Loại lỗi kết nối của tab [loc] khi [phaseFor] = error (null nếu là lỗi nghiệp vụ).
  NetworkErrorKind? errorKindFor(String loc) =>
      loc == BookingHistoryFilter.all ? _networkKind : _filterError[loc]?.networkKind;

  String errorMessageFor(String loc) => loc == BookingHistoryFilter.all
      ? 'Không tải được lịch đặt sân. Vui lòng thử lại.'
      : (_filterError[loc]?.message ?? 'Không tải được danh sách. Vui lòng thử lại.');

  /// Loại lỗi kết nối đang hiển thị ở filter hiện tại (để vẽ banner đỏ đáy); null nếu không lỗi.
  NetworkErrorKind? get visibleErrorKind {
    final loc = _currentLoc;
    if (loc == BookingHistoryFilter.all) return _loadFailed && !_loading ? _networkKind : null;
    if (_filterLoading.contains(loc)) return null;
    return _filterError[loc]?.networkKind;
  }

  // TẢI

  /// Đổi tab: luôn gọi API (không dùng danh sách đã có), vòng xoay hiện ngay (G11.I10).
  void selectFilter(String loc) {
    _currentLoc = loc;
    safeNotify();
    loadFor(loc);
  }

  /// Tải mới danh sách của một filter: `tat_ca` do [loadMyBookings] tải; filter khác tải riêng và bỏ danh sách cũ.
  void loadFor(String loc) {
    if (!ApiClient.hasToken) return;
    if (loc == BookingHistoryFilter.all) {
      loadMyBookings();
      return;
    }
    _filterCache.remove(loc);
    safeNotify();
    ensureFilterLoaded(loc, force: true);
  }

  /// Tải danh sách của một filter (không phải `tat_ca`) nếu chưa có cache.
  Future<void> ensureFilterLoaded(String loc, {bool force = false}) async {
    if (loc == BookingHistoryFilter.all || !ApiClient.hasToken) return;
    if (_filterLoading.contains(loc)) return;
    if (!force && _filterCache.containsKey(loc)) return;
    _filterLoading.add(loc);
    _filterError.remove(loc);
    safeNotify();
    try {
      final list = await _repo.fetchMyBookings(_courtsOf(), loc: loc);
      if (isDisposed) return;
      _filterCache[loc] = list;
      _filterLoading.remove(loc);
    } on ApiException catch (error) {
      if (isDisposed) return;
      _filterLoading.remove(loc);
      _filterCache.remove(loc); // lỗi thì KHÔNG hiện danh sách cũ
      _filterError[loc] = error;
    } catch (_) {
      if (isDisposed) return;
      _filterLoading.remove(loc);
      _filterCache.remove(loc);
      _filterError[loc] = const ApiException('Không tải được danh sách. Vui lòng thử lại.');
    }
    safeNotify();
  }

  /// Tải lại lịch đặt (và filter đang xem).
  Future<void> refreshAll() async {
    final loc = _currentLoc;
    await Future.wait<void>([
      loadMyBookings(),
      if (loc != BookingHistoryFilter.all) ensureFilterLoaded(loc, force: true),
    ]);
  }

  /// Kéo xuống làm mới: `RefreshIndicator` tự xoay.
  Future<void> pullRefresh() async {
    _pulling = true;
    try {
      await refreshAll();
    } finally {
      _pulling = false;
    }
  }

  /// Tải lại ngầm sau thao tác của khách (hủy, thanh toán, báo cáo...), không phủ vòng xoay.
  Future<void> refreshQuiet() async {
    _quiet = true;
    try {
      await loadMyBookings();
    } finally {
      _quiet = false;
    }
    safeNotify();
  }

  /// Bỏ mọi danh sách filter đã tải (sau khi hủy đơn).
  void clearFilterCache() {
    _filterCache.clear();
    safeNotify();
  }

  /// Thẻ đơn chờ duyệt có đồng hồ về 0 → tải lại ngầm (app KHÔNG tự đổi trạng thái đơn; G11.J8.7).
  /// Nhiều thẻ cùng về 0 một lúc thì chỉ tải một lần (gộp trong 5 giây).
  void onConfirmCountdownZero() {
    if (isDisposed || !ApiClient.hasToken) return;
    final now = DateTime.now();
    final last = _lastZeroReloadAt;
    if (last != null && now.difference(last) < const Duration(seconds: 5)) return;
    _lastZeroReloadAt = now;
    refreshQuiet();
  }

  // ĐƠN CHỜ MỞ (G11.J9)

  /// Có đơn đang chờ mở (từ thông báo `payment_auto_cancelled`...) → true.
  bool get hasPendingBooking => AppNavigation.peekPendingBookingId() != null;

  /// Lấy đơn chờ mở khi danh sách đã tải xong (và xóa yêu cầu). Đang tải → null và giữ lại, lần cập nhật sau thử tiếp.
  /// Không có trong danh sách → null (yêu cầu vẫn bị xóa).
  Booking? takePendingBooking() {
    if (_loading) return null;
    final id = AppNavigation.peekPendingBookingId();
    if (id == null) return null;
    AppNavigation.clearPendingBookingId();
    final index = _bookings.indexWhere((b) => b.apiId == id);
    return index >= 0 ? _bookings[index] : null;
  }

  // THAO TÁC TRÊN ĐƠN

  String resolveFileUrl(String path) => _repo.resolveFileUrl(path);

  /// Xem trước tiền hoàn nếu hủy ngay (cảnh báo đúng trường hợp 100% / 50% / không hoàn).
  Future<HistoryActionResult<CancelPreview>> previewCancel(int bookingId) async {
    try {
      return HistoryActionResult<CancelPreview>.success(await _repo.previewCancel(bookingId));
    } on ApiException catch (error) {
      return _failure<CancelPreview>(error);
    } catch (_) {
      return const HistoryActionResult<CancelPreview>.failed();
    }
  }

  /// Hủy đơn. Đơn được hoàn tiền thì BẮT BUỘC [refundAccount].
  Future<HistoryActionResult<CancelResult>> cancelBooking(int bookingId, {RefundAccountInput? refundAccount}) async {
    try {
      return HistoryActionResult<CancelResult>.success(
        await _repo.cancelBooking(bookingId, refundAccount: refundAccount),
      );
    } on ApiException catch (error) {
      return _failure<CancelResult>(error);
    } catch (_) {
      return const HistoryActionResult<CancelResult>.failed();
    }
  }

  /// Khách từ chối chuyển sân: hủy các buổi đã chuyển + hoàn 100%.
  Future<HistoryActionResult<CancelResult>> rejectCourtMove(int bookingId) async {
    try {
      return HistoryActionResult<CancelResult>.success(await _repo.rejectCourtMove(bookingId));
    } on ApiException catch (error) {
      return HistoryActionResult<CancelResult>.apiError(error);
    } catch (_) {
      return const HistoryActionResult<CancelResult>.failed();
    }
  }

  /// Khách đồng ý chuyển sân (chốt cho cả đợt).
  Future<HistoryActionResult<void>> acceptCourtMove(int bookingId) async {
    try {
      await _repo.acceptCourtMove(bookingId);
      return const HistoryActionResult<void>.success();
    } on ApiException catch (error) {
      return HistoryActionResult<void>.apiError(error);
    } catch (_) {
      return const HistoryActionResult<void>.failed();
    }
  }

  /// Xóa đánh giá của mình ([reviewId] là buổi đang giữ đánh giá).
  Future<HistoryActionResult<void>> deleteReview({required int venueId, required int reviewId}) async {
    try {
      await _repo.deleteReview(venueId: venueId, bookingId: reviewId);
      return const HistoryActionResult<void>.success();
    } on ApiException catch (error) {
      return HistoryActionResult<void>.apiError(error);
    } catch (_) {
      return const HistoryActionResult<void>.failed();
    }
  }

  HistoryActionResult<T> _failure<T>(ApiException error) {
    if (error.code == 'PAYMENT_CONFIRMING') {
      // Backend phát hiện đơn vừa chuyển sang chờ duyệt (app chưa kịp cập nhật): mời liên hệ chủ sân.
      return HistoryActionResult<T>.contactOwner(
        ownerPhone: error.data?['soDienThoaiChuSan']?.toString(),
        ownerPhone2: error.data?['soDienThoaiPhuChuSan']?.toString(),
      );
    }
    return HistoryActionResult<T>.apiError(error);
  }
}
