import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/time/server_clock.dart';
import 'package:badminton_app/core/utils/confirm_deadline.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/core/utils/phone_utils.dart';
import 'package:badminton_app/core/utils/validators.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/booking/data/booking_repository.dart';
import 'package:badminton_app/features/booking/model/booking_cluster_model.dart';
import 'package:badminton_app/features/booking/model/schedule_model.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/model/booking_model.dart';

/// Lưu số điện thoại vào tài khoản đang đăng nhập (do `main.dart` cấp, vì đặt sân không import `profile`).
typedef SaveAccountPhone = Future<void> Function(String phone);

/// Kết cục một lần bấm "Xác nhận & thanh toán" ([BookingConfirmViewModel.submit]).
enum BookingSubmitStatus {
  /// Đơn đã tạo: View gọi `onBooked(booking)` rồi mở màn thanh toán.
  created,

  /// Ghi chú sai: View hiện SnackBar [BookingSubmitResult.message].
  noteInvalid,

  /// Tên/SĐT sai: lỗi nằm ở [BookingConfirmViewModel.nameError] / [BookingConfirmViewModel.phoneError].
  fieldsInvalid,

  /// 409: có cụm vừa bị đặt/khóa. View (nếu [BookingSubmitResult.conflicts] rỗng thì báo
  /// [BookingSubmitResult.message]) rồi đóng màn, trả danh sách cụm trùng cho màn lịch.
  conflict,

  /// 429: bị chặn tạm vì hủy/để hết hạn giữ chỗ quá nhiều lần. View hiện hộp thoại [BookingSubmitResult.message].
  rateLimited,

  /// Mất kết nối: View hiện banner đỏ đáy với [BookingSubmitResult.error]; giữ nguyên dữ liệu đã nhập.
  connectionError,

  /// Lỗi khác (401, nghiệp vụ, không đọc được phản hồi): View hiện SnackBar [BookingSubmitResult.message].
  failed,

  /// Đang gửi dở hoặc màn đã đóng: bỏ qua.
  ignored,
}

class BookingSubmitResult {
  final BookingSubmitStatus status;
  final String? message;
  final Booking? booking;
  final List<ConflictCluster> conflicts;
  final ApiException? error;

  const BookingSubmitResult(
    this.status, {
    this.message,
    this.booking,
    this.conflicts = const [],
    this.error,
  });
}

/// State + logic của màn xác nhận đặt sân: tổng hợp cụm, kiểm tên/SĐT/ghi chú (`05-validation.md`),
/// gọi `POST /khach/dat-san/nhieu` và phân loại lỗi (`06-errors.md`). Không giữ `BuildContext`.
///
/// Văn bản tên/SĐT/ghi chú do View giữ (`TextEditingController`) và truyền vào [submit].
class BookingConfirmViewModel extends SafeChangeNotifier {
  BookingConfirmViewModel({
    required this.court,
    required this.schedule,
    required this.date,
    required this.clusters,
    required this.totalPrice,
    required SaveAccountPhone saveAccountPhone,
    BookingRepository? repository,
  })  : _saveAccountPhone = saveAccountPhone,
        _repo = repository ?? BookingRepository.instance;

  final Court court;
  final VenueSchedule schedule;
  final DateTime date;

  /// Các cụm đã gộp (mỗi cụm = một sân + một khoảng giờ liền nhau), sắp theo giờ.
  final List<BookingCluster> clusters;

  /// Tổng tiền tính ở màn lịch (số cuối cùng do backend tính khi đặt).
  final int totalPrice;
  final SaveAccountPhone _saveAccountPhone;
  final BookingRepository _repo;

  bool _saveToAccount = false;
  bool _submitting = false;
  String? _nameError;
  String? _phoneError;

  bool get saveToAccount => _saveToAccount;
  bool get submitting => _submitting;
  String? get nameError => _nameError;
  String? get phoneError => _phoneError;

  /// Điền sẵn tên/SĐT từ tài khoản đang đăng nhập.
  String get initialName => CurrentSession.current?.fullName ?? '';
  String get initialPhone => CurrentSession.current?.phone ?? '';

  int get totalMinutes => clusters.fold<int>(0, (sum, c) => sum + c.minutes);

  /// Giá niêm yết của một cụm (null nếu chưa có bảng giá).
  int? priceOf(BookingCluster cluster) => schedule.priceFor(cluster.startMinute, cluster.endMinute);

  void setSaveToAccount(bool value) {
    _saveToAccount = value;
    safeNotify();
  }

  /// Chỉ hỏi "lưu số điện thoại" khi số nhập khác số của tài khoản.
  bool canOfferSavePhone(String phoneText) {
    final session = CurrentSession.current;
    if (session == null || !PhoneUtils.isValidMobile(phoneText)) return false;
    return PhoneUtils.normalize(phoneText) != session.phone;
  }

  /// Mức hạn duyệt DỰ KIẾN (dai 2 giờ | vua 30 phút | gap 15 phút) theo cụm sớm nhất, tính theo giờ máy chủ
  /// ước lượng (giả định giờ Việt Nam). Chỉ để báo trước; hạn thật do BE chốt lúc khách gửi ảnh.
  String? get estimatedLevel {
    if (clusters.isEmpty) return null;
    final startMinute = clusters.fold<int>(24 * 60, (m, c) => c.startMinute < m ? c.startMinute : m);
    final start = DateTime(date.year, date.month, date.day).add(Duration(minutes: startMinute));
    return ConfirmDeadline.levelForMinutes(start.difference(ServerClock.now()).inMinutes);
  }

  /// Kiểm đầu vào rồi tạo đơn. Không đổi trạng thái sau khi tạo thành công (màn sắp được thay bằng màn thanh toán).
  Future<BookingSubmitResult> submit({
    required String name,
    required String phoneText,
    required String note,
  }) async {
    if (_submitting) return const BookingSubmitResult(BookingSubmitStatus.ignored);

    final trimmedName = name.trim();
    final nameError = Validators.bookingName(trimmedName);
    final phoneError = Validators.phone(phoneText);
    final noteError = Validators.note(note);
    if (noteError != null) {
      return BookingSubmitResult(BookingSubmitStatus.noteInvalid, message: noteError);
    }
    if (nameError != null || phoneError != null) {
      _nameError = nameError;
      _phoneError = phoneError;
      safeNotify();
      return const BookingSubmitResult(BookingSubmitStatus.fieldsInvalid);
    }

    _submitting = true;
    _nameError = null;
    _phoneError = null;
    safeNotify();

    final phone = PhoneUtils.normalize(phoneText);
    try {
      final created = await _repo.createMultiBooking(
        venueId: schedule.venueId,
        date: date,
        clusters: clusters,
        name: trimmedName,
        phone: phone,
        note: note,
      );

      if (_saveToAccount && canOfferSavePhone(phoneText)) {
        try {
          await _saveAccountPhone(phone);
        } catch (_) {
          // Không ảnh hưởng đơn đã tạo.
        }
      }
      if (isDisposed) return const BookingSubmitResult(BookingSubmitStatus.ignored);

      final courtNames = <String>[];
      for (final cluster in clusters) {
        if (!courtNames.contains(cluster.courtName)) courtNames.add(cluster.courtName);
      }
      final booking = Booking(
        id: created.orderCode,
        court: court,
        date: date,
        timeSlot: formatMinutesAsHm(clusters.first.startMinute),
        durationMinutes: totalMinutes,
        totalPrice: created.totalAmount,
        status: 'Chờ xác nhận',
        paymentStatus: 'Chờ thanh toán',
        paymentMethod: 'Chuyển khoản QR',
        apiId: created.bookingId,
        courtName: courtNames.join(', '),
        contactName: trimmedName,
        contactPhone: phone,
      );
      return BookingSubmitResult(BookingSubmitStatus.created, booking: booking);
    } on ApiException catch (error) {
      if (isDisposed) return const BookingSubmitResult(BookingSubmitStatus.ignored);
      _submitting = false;
      safeNotify();
      if (error.isConflict) {
        // Có cụm vừa bị đặt/khóa: không giữ cụm nào (tất cả hoặc không). Quay lại bảng lịch kèm danh sách cụm
        // trùng để khách sửa riêng các cụm đó (màn lịch tải lại và báo chi tiết).
        return BookingSubmitResult(
          BookingSubmitStatus.conflict,
          message: error.message,
          conflicts: ConflictCluster.listFrom(error.data),
        );
      }
      if (error.statusCode == 429) {
        // `message` đã là câu đọc được.
        return BookingSubmitResult(BookingSubmitStatus.rateLimited, message: error.message);
      }
      if (error.isUnauthorized) {
        return const BookingSubmitResult(
          BookingSubmitStatus.failed,
          message: 'Phiên đăng nhập đã hết hạn. Bạn hãy đăng nhập lại để tiếp tục đặt sân nhé.',
        );
      }
      if (error.isConnectionError) {
        // Giữ nguyên tên/SĐT/ghi chú đã nhập; không tạo đơn/QR và không tự gửi lại.
        return BookingSubmitResult(BookingSubmitStatus.connectionError, error: error);
      }
      return BookingSubmitResult(BookingSubmitStatus.failed, message: error.message);
    } catch (_) {
      if (isDisposed) return const BookingSubmitResult(BookingSubmitStatus.ignored);
      _submitting = false;
      safeNotify();
      return const BookingSubmitResult(
        BookingSubmitStatus.failed,
        message: 'Chưa đặt được sân. Vui lòng thử lại.',
      );
    }
  }
}
