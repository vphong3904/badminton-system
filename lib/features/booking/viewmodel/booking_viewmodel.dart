import 'dart:async';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/realtime_reloader.dart';
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/time/server_clock.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/core/utils/time_utils.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/booking/data/booking_repository.dart';
import 'package:badminton_app/features/booking/model/booking_cluster_model.dart';
import 'package:badminton_app/features/booking/model/cell_state_model.dart';
import 'package:badminton_app/features/booking/model/schedule_model.dart';

/// Tổng hợp phần khách đang chọn (thanh đáy màn lịch).
class BookingSelectionSummary {
  final List<BookingCluster> clusters;
  final int totalMinutes;

  /// Tổng tiền các cụm đã có giá (chỉ hiển thị khi [priceMissing] = false).
  final int totalPrice;

  /// Có cụm nằm ngoài bảng giá.
  final bool priceMissing;

  const BookingSelectionSummary({
    required this.clusters,
    required this.totalMinutes,
    required this.totalPrice,
    required this.priceMissing,
  });

  bool get hasSelection => clusters.isNotEmpty;
}

/// Kết quả bấm "Đặt lịch" ([BookingViewModel.prepareConfirm]).
class BookingProceedResult {
  /// Lý do chưa sang được bước xác nhận (View hiện SnackBar); null khi hợp lệ hoặc chưa chọn gì.
  final String? message;
  final List<BookingCluster> clusters;
  final int totalPrice;
  final bool isOk;

  const BookingProceedResult.blocked(String this.message)
      : clusters = const [],
        totalPrice = 0,
        isOk = false;

  /// Chưa có lịch hoặc chưa chọn ô nào: không làm gì, không báo gì.
  const BookingProceedResult.nothing()
      : message = null,
        clusters = const [],
        totalPrice = 0,
        isOk = false;

  const BookingProceedResult.ok({required this.clusters, required this.totalPrice})
      : message = null,
        isOk = true;
}

/// State + logic của màn "Đặt lịch ngày": ngày, độ dài ô, lịch trống, các ô đang chọn, gộp cụm,
/// kiểm tối thiểu theo cụm, tải lịch (chống kết quả về muộn bằng `_loadToken`) và nghe socket realtime.
///
/// Không giữ `BuildContext`: thông báo tức thời (vd ô vừa có người đặt) gửi qua [onNotice] cho View hiện SnackBar.
class BookingViewModel extends SafeChangeNotifier {
  BookingViewModel({
    required this.venueId,
    required this.venueName,
    BookingRepository? repository,
  }) : _repo = repository ?? BookingRepository.instance;

  /// Mã cơ sở trên backend; null nếu cơ sở chưa liên kết với hệ thống đặt sân.
  final int? venueId;
  final String venueName;
  final BookingRepository _repo;

  /// View gán để hiện SnackBar cho thông báo do realtime sinh ra.
  void Function(String message)? onNotice;

  DateTime _date = _dateOnly(ServerClock.now());
  int _unit = 30; // độ dài mỗi ô (phút)
  bool _unitChosen = false;

  VenueSchedule? _schedule;
  bool _loading = true;
  String? _error;

  /// Lỗi kết nối khi tải lịch (G11.I12): thẻ lỗi + Thử lại + banner đỏ đáy. Đặt sân bắt buộc online.
  NetworkErrorKind? _netKind;
  int _loadToken = 0;

  /// Tăng mỗi khi View cần cuộn bảng tới giờ hiện tại (sau khi tải lịch / đổi độ dài ô).
  int _scrollRequest = 0;

  /// Ô đã chọn: mã sân → các giờ bắt đầu (phút) của ô, mỗi ô dài [unit] phút.
  final Map<int, Set<int>> _sel = {};

  StreamSubscription<dynamic>? _scheduleSub;
  StreamSubscription<dynamic>? _reconnectedSub;
  RealtimeReloader? _realtime;

  DateTime get date => _date;
  int get unit => _unit;
  VenueSchedule? get schedule => _schedule;
  bool get loading => _loading;
  String? get error => _error;
  NetworkErrorKind? get netKind => _netKind;
  int get scrollRequest => _scrollRequest;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Bắt đầu nghe socket và tải lịch lần đầu (View gọi một lần trong `initState`).
  void init() {
    _scheduleSub = SocketService.instance.on('lich-san:doi').listen(_onScheduleChanged);
    _reconnectedSub = SocketService.instance.on(SocketService.eventReconnected).listen((_) {
      _watchSchedule();
      load(keepSelection: true, silent: true);
    });
    load();
    // Sân đóng/mở, đổi bảng giá, thêm sân… (không chỉ ô giờ) → tải lại lịch, giữ phần đang chọn.
    _realtime = RealtimeReloader(
      loai: const ['co-so', 'lich'],
      khop: (d) => sameId(d['maCoSo'], venueId),
      onChange: () {
        if (!isDisposed) load(keepSelection: true, silent: true);
      },
    );
  }

  @override
  void dispose() {
    _realtime?.dispose();
    _scheduleSub?.cancel();
    _reconnectedSub?.cancel();
    SocketService.instance.unwatchSchedule();
    super.dispose();
  }

  // Socket

  void _watchSchedule() {
    final id = venueId;
    if (id == null) return; // watchSchedule ghi nhớ phòng để tự vào lại sau reconnect
    SocketService.instance.watchSchedule(id, toApiDate(_date));
  }

  void _onScheduleChanged(dynamic raw) {
    if (raw is! Map || isDisposed) return;
    final eventVenue = raw['maCoSo'];
    final eventDate = (raw['ngay'] ?? '').toString();
    final eventVenueId = eventVenue is num ? eventVenue.toInt() : int.tryParse('$eventVenue');
    if (venueId == null ||
        (eventVenueId != null && eventVenueId != venueId) ||
        (eventDate.isNotEmpty && eventDate != toApiDate(_date))) {
      return;
    }
    final current = _schedule;
    final slots = (raw['cacSlot'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    if (slots.isEmpty || current == null) return;

    var selectionLost = false;
    final updatedCourts = current.courts.map((court) {
      final changes = slots.where((slot) => int.tryParse('${slot['maSan']}') == court.id).toList();
      if (changes.isEmpty) return court;
      final busy = [...court.busy];
      for (final slot in changes) {
        final startText = (slot['gioBatDau'] ?? '').toString();
        final endText = (slot['gioKetThuc'] ?? '').toString();
        if (startText.length < 5 || endText.length < 5) continue;
        final start = int.parse(startText.substring(0, 2)) * 60 + int.parse(startText.substring(3, 5));
        final end = int.parse(endText.substring(0, 2)) * 60 + int.parse(endText.substring(3, 5));
        final state = (slot['trangThai'] ?? '').toString();
        final remaining = <BusyRange>[];
        for (final range in busy) {
          if (!range.overlaps(start, end)) {
            remaining.add(range);
          } else {
            if (range.startMinute < start) {
              remaining.add(BusyRange(range.startMinute, start, locked: range.locked, reason: range.reason));
            }
            if (range.endMinute > end) {
              remaining.add(BusyRange(end, range.endMinute, locked: range.locked, reason: range.reason));
            }
          }
        }
        busy
          ..clear()
          ..addAll(remaining);
        if (state == 'booked' || state == 'locked') {
          busy.add(BusyRange(start, end, locked: state != 'booked'));
          final selected = _sel[court.id];
          if (selected != null) {
            final remove = selected.where((m) => m < end && m + _unit > start).toList();
            if (remove.isNotEmpty) selectionLost = true;
            selected.removeWhere((m) => m < end && m + _unit > start);
            if (selected.isEmpty) _sel.remove(court.id);
          }
        }
      }
      return CourtSchedule(id: court.id, name: court.name, busy: busy, closed: court.closed);
    }).toList();

    _schedule = VenueSchedule(
      venueId: current.venueId,
      name: current.name,
      address: current.address,
      phone: current.phone,
      date: current.date,
      openMinute: current.openMinute,
      closeMinute: current.closeMinute,
      minMinutes: current.minMinutes,
      maxLateMinutes: current.maxLateMinutes,
      courts: updatedCourts,
      prices: current.prices,
    );
    safeNotify();
    if (selectionLost) onNotice?.call('Khung giờ vừa có người đặt, vui lòng chọn lại.');
    // Slot được cập nhật ngay từ payload; REST là nguồn đối chiếu chuẩn.
    load(keepSelection: true, silent: true);
  }

  // Tải lịch

  /// [keepSelection]: sau khi backend báo trùng, giữ lại các ô còn trống để khách chỉ sửa riêng cụm bị trùng.
  /// [silent]: tải ngầm (realtime) — không bật vòng quay, lỗi mạng mà đã có lịch thì giữ nguyên bảng.
  Future<void> load({bool keepSelection = false, bool silent = false}) async {
    final id = venueId;
    if (id == null) {
      _loading = false;
      _error = 'Cơ sở "$venueName" chưa liên kết với hệ thống đặt sân '
          '(thiếu mã cơ sở trên backend).';
      safeNotify();
      return;
    }

    final token = ++_loadToken;
    if (!silent) {
      _loading = true;
      _error = null;
      _netKind = null;
      safeNotify();
    }

    try {
      final schedule = await _repo.fetchSchedule(id, _date);
      if (isDisposed || token != _loadToken) return;
      // Tải ngầm chỉ cuộn lại khi bảng vừa xuất hiện lại (chưa có lịch / đang hiện thẻ lỗi mạng); còn lại giữ vị trí khách đang xem.
      final shouldScroll = !silent || _schedule == null || _netKind != null || _error != null;
      _schedule = schedule;
      _loading = false;
      _error = null;
      _netKind = null;
      if (!_unitChosen) {
        _unit = schedule.minMinutes >= 60 ? 60 : 30;
        _unitChosen = true;
      }
      if (keepSelection) {
        _pruneSelection(schedule);
      } else {
        _sel.clear();
      }
      if (shouldScroll) _scrollRequest++;
      safeNotify();
      _watchSchedule();
    } on ApiException catch (error) {
      if (isDisposed || token != _loadToken) return;
      if (error.isConnectionError) {
        // Tải ngầm (realtime) lỗi mạng mà đã có lịch thì giữ nguyên bảng giờ khách đang chọn.
        if (silent && _schedule != null) return;
        _loading = false;
        _error = null;
        _netKind = error.networkKind;
        safeNotify();
        return;
      }
      _loading = false;
      _error = error.message;
      safeNotify();
    } catch (_) {
      if (isDisposed || token != _loadToken) return;
      _loading = false;
      _error = 'Dữ liệu lịch không hợp lệ. Vui lòng thử lại.';
      safeNotify();
    }
  }

  // Lưới giờ + trạng thái ô

  /// Giờ bắt đầu (phút) của từng cột. G17 YC-2: ô đầu = ceil(mở/30)×30, ô cuối kết thúc = floor(đóng/30)×30
  /// (BE chỉ nhận giờ theo mốc 30').
  List<int> get cellStarts {
    final schedule = _schedule;
    if (schedule == null) return const [];
    final starts = <int>[];
    for (var m = schedule.firstSlotMinute; m + _unit <= schedule.lastSlotEndMinute; m += _unit) {
      starts.add(m);
    }
    return starts;
  }

  /// Chỉ số cột của giờ hiện tại (0 nếu đang xem ngày khác hôm nay) để View cuộn tới.
  int get nowColumnIndex {
    final schedule = _schedule;
    if (schedule == null) return 0;
    final now = ServerClock.now();
    if (_date != _dateOnly(now)) return 0;
    final minute = now.hour * 60 + now.minute;
    return ((minute - schedule.firstSlotMinute) / _unit).floor(); // G17 YC-2: lưới đã làm tròn mốc 30'
  }

  bool _isPast(int start) {
    final now = ServerClock.now();
    final today = _dateOnly(now);
    if (_date.isBefore(today)) return true;
    if (_date.isAfter(today)) return false;
    return start <= now.hour * 60 + now.minute;
  }

  /// Trạng thái của ô không tính phần đang chọn.
  BookingCellState _baseState(VenueSchedule schedule, CourtSchedule court, int start) {
    final end = start + _unit;
    if (court.closed) return BookingCellState.closed;
    final busy = court.busyAt(start, end);
    if (busy != null) {
      return busy.locked ? BookingCellState.locked : BookingCellState.booked;
    }
    if (_isPast(start)) return BookingCellState.past;
    if (schedule.priceFor(start, end) == null) return BookingCellState.noPrice;
    return BookingCellState.free;
  }

  BookingCellState cellStateOf(CourtSchedule court, int start) {
    if (_sel[court.id]?.contains(start) ?? false) return BookingCellState.selected;
    return _baseState(_schedule!, court, start);
  }

  // Chọn ô

  /// Bỏ các ô không còn trống (vừa bị người khác đặt / chủ sân khóa) sau khi tải lại lịch.
  void _pruneSelection(VenueSchedule schedule) {
    for (final court in schedule.courts) {
      _sel[court.id]?.removeWhere(
        (start) => _baseState(schedule, court, start) != BookingCellState.free,
      );
    }
    _sel.removeWhere((courtId, starts) =>
        starts.isEmpty || !schedule.courts.any((court) => court.id == courtId));
  }

  void clearSelection() {
    _sel.clear();
    safeNotify();
  }

  /// Chạm một ô: chọn / bỏ chọn. Ô không chọn được thì trả thông báo để View hiện SnackBar (null = đã đổi lựa chọn).
  String? tapCell(CourtSchedule court, int start) {
    final schedule = _schedule;
    if (schedule == null) return null;
    switch (_baseState(schedule, court, start)) {
      case BookingCellState.closed:
        return 'Sân hiện tại tạm đóng.';
      case BookingCellState.booked:
        return 'Khung giờ này đã có người đặt.';
      case BookingCellState.locked:
        return 'Sân đang bị khóa trong khung giờ này.';
      case BookingCellState.past:
        return 'Khung giờ này đã qua.';
      case BookingCellState.noPrice:
        return 'Khung giờ này chưa có bảng giá.';
      case BookingCellState.free:
      case BookingCellState.selected:
        break;
    }

    // Chạm để chọn / bỏ chọn từng ô; không giới hạn số sân hay số khung giờ.
    final starts = _sel.putIfAbsent(court.id, () => <int>{});
    if (!starts.remove(start)) starts.add(start);
    if (starts.isEmpty) _sel.remove(court.id);
    safeNotify();
    return null;
  }

  /// Gộp các ô đã chọn thành cụm: cùng sân, ô liền nhau (kết thúc ô trước = bắt đầu ô sau). Sắp theo giờ rồi sân.
  List<BookingCluster> get clusters {
    final schedule = _schedule;
    if (schedule == null) return const [];
    final result = <BookingCluster>[];
    for (final court in schedule.courts) {
      final starts = (_sel[court.id] ?? const <int>{}).toList()..sort();
      int? from;
      int? to;
      for (final start in starts) {
        if (from != null && to == start) {
          to = start + _unit;
          continue;
        }
        if (from != null && to != null) {
          result.add(BookingCluster(
            courtId: court.id,
            courtName: court.name,
            startMinute: from,
            endMinute: to,
          ));
        }
        from = start;
        to = start + _unit;
      }
      if (from != null && to != null) {
        result.add(BookingCluster(
          courtId: court.id,
          courtName: court.name,
          startMinute: from,
          endMinute: to,
        ));
      }
    }
    result.sort((a, b) {
      final byStart = a.startMinute.compareTo(b.startMinute);
      return byStart != 0 ? byStart : a.courtId.compareTo(b.courtId);
    });
    return result;
  }

  BookingSelectionSummary get summary {
    final schedule = _schedule;
    final list = clusters;
    var totalMinutes = 0;
    var total = 0;
    var priceMissing = false;
    if (schedule != null) {
      for (final cluster in list) {
        totalMinutes += cluster.minutes;
        final price = schedule.priceFor(cluster.startMinute, cluster.endMinute);
        if (price == null) {
          priceMissing = true;
        } else {
          total += price;
        }
      }
    }
    return BookingSelectionSummary(
      clusters: list,
      totalMinutes: totalMinutes,
      totalPrice: total,
      priceMissing: priceMissing,
    );
  }

  // Đổi ngày / độ dài ô

  Future<void> changeDate(DateTime picked) async {
    final date = _dateOnly(picked);
    if (date == _date) return;
    _date = date;
    safeNotify();
    SocketService.instance.unwatchSchedule();
    await load();
  }

  void changeUnit(int picked) {
    if (picked == _unit) return;
    _unit = picked;
    _sel.clear();
    _scrollRequest++;
    safeNotify();
  }

  // Sang bước xác nhận

  /// Kiểm điều kiện trước khi sang màn xác nhận: còn phiên, mỗi CỤM đủ tối thiểu, mọi cụm có giá.
  BookingProceedResult prepareConfirm() {
    final schedule = _schedule;
    final list = clusters;
    if (schedule == null || list.isEmpty) {
      return const BookingProceedResult.nothing();
    }
    if (!ApiClient.hasToken) {
      return const BookingProceedResult.blocked(
        'Phiên đăng nhập đã hết. Vui lòng đăng nhập lại để đặt sân.',
      );
    }
    // Tối thiểu tính theo CỤM sau khi gộp (vd tối thiểu 120': sân 1 11–12 + 12–13 hợp lệ).
    final shortOnes = list.where((c) => c.minutes < schedule.minMinutes).toList();
    if (shortOnes.isNotEmpty) {
      final first = shortOnes.first;
      final more = shortOnes.length > 1 ? ' (và ${shortOnes.length - 1} cụm khác)' : '';
      return BookingProceedResult.blocked(
        '${first.courtName}, ${formatHourLabel(first.startMinute)} - '
        '${formatHourLabel(first.endMinute)} chỉ ${first.minutes} phút, cơ sở yêu cầu '
        'tối thiểu ${schedule.minMinutes} phút. Vui lòng chọn thêm giờ$more.',
      );
    }
    var total = 0;
    for (final cluster in list) {
      final price = schedule.priceFor(cluster.startMinute, cluster.endMinute);
      if (price == null) {
        return const BookingProceedResult.blocked('Khung giờ đã chọn chưa có bảng giá.');
      }
      total += price;
    }
    return BookingProceedResult.ok(clusters: list, totalPrice: total);
  }
}
