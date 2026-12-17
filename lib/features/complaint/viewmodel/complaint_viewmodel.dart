import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/complaint/data/complaint_repository.dart';
import 'package:badminton_app/features/complaint/model/complaint_model.dart';

/// Kết quả một lần bấm "Gửi khiếu nại" ([ComplaintViewModel.submit]).
enum ComplaintSubmitStatus {
  /// Gửi thành công.
  sent,

  /// Chưa hợp lệ (chưa chọn lý do / thiếu mô tả "Lý do khác"); lỗi nằm ở `reasonError`/`descError`.
  invalid,

  /// Mất kết nối: View hiện thẻ lỗi mạng ([ComplaintSubmitResult.error]) và cho thử lại.
  connectionError,

  /// Lỗi khác (đã khiếu nại rồi, lỗi nghiệp vụ...); nội dung ở `error`/`alreadySent`.
  failed,
}

class ComplaintSubmitResult {
  final ComplaintSubmitStatus status;

  /// Lỗi gốc khi [status] = `connectionError` (đưa cho `handleNetworkError`).
  final Object? error;

  const ComplaintSubmitResult(this.status, [this.error]);
}

/// State + logic của khiếu nại, gồm hai việc độc lập (mỗi View tự tạo một instance):
/// 1. **Danh sách "Khiếu nại của tôi"**: [load], [items], [loading], [loadError].
/// 2. **Form gửi khiếu nại**: chọn lý do, kiểm đầu vào, gửi ([select], [submit]).
///
/// Không dùng `BuildContext`/`material`: View tự hiện hộp thoại, SnackBar và điều hướng.
class ComplaintViewModel extends ChangeNotifier {
  ComplaintViewModel({ComplaintRepository? repository}) : _repo = repository ?? const ComplaintRepository();

  final ComplaintRepository _repo;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---------------------------------------------------------------- danh sách

  List<ComplaintItem> _items = const [];
  bool _loading = true;
  String? _loadError;

  List<ComplaintItem> get items => _items;
  bool get loading => _loading;
  String? get loadError => _loadError;

  /// Tải danh sách khiếu nại của tôi. [silent] = tải ngầm (realtime): không hiện vòng xoay,
  /// và nếu lỗi mà đã có danh sách thì giữ nguyên danh sách.
  Future<void> load({bool silent = false}) async {
    if (!silent) {
      _loading = true;
      _loadError = null;
      _notify();
    }
    try {
      final items = await _repo.fetchMine();
      if (_disposed) return;
      _items = items;
      _loadError = null;
      _loading = false;
      _notify();
    } on ApiException catch (e) {
      if (_disposed || (silent && _items.isNotEmpty)) return;
      _loadError = e.message;
      _loading = false;
      _notify();
    } catch (_) {
      if (_disposed || (silent && _items.isNotEmpty)) return;
      _loadError = 'Không tải được danh sách khiếu nại. Vui lòng thử lại.';
      _loading = false;
      _notify();
    }
  }

  /// G11.K10: mã đơn của khiếu nại [complaintId] nếu đó là khiếu nại "bị từ chối thanh toán" đã được
  /// Admin chấp nhận; ngược lại (hoặc lỗi mạng) trả null. Dùng khi chạm thông báo kết quả khiếu nại.
  Future<int?> findUpheldRejectedPaymentBookingId(int complaintId) async {
    try {
      final items = await _repo.fetchMine();
      for (final c in items) {
        if (c.id == complaintId && c.rejectedPayment && c.status == ComplaintStatus.upheld) return c.bookingId;
      }
    } catch (_) {
      // Lỗi mạng: nơi gọi rơi về màn "Khiếu nại của tôi".
    }
    return null;
  }

  // --------------------------------------------------------------------- form

  /// Độ dài tối đa của mô tả.
  static const int maxLength = 700;

  /// Mô tả tối thiểu khi chọn "Lý do khác" — khớp backend (validators/customer.js › guiKhieuNai).
  static const int otherMinLength = 5;

  ComplaintCategory? _selected; // bắt buộc chọn trước khi gửi
  bool _sending = false;
  bool _alreadySent = false; // 409: đơn này đã khiếu nại → chỉ còn nút Đóng
  String? _reasonError; // chưa chọn lý do
  String? _descError; // chọn "Lý do khác" nhưng chưa nhập mô tả
  String? _error; // lỗi từ máy chủ / mạng

  ComplaintCategory? get selected => _selected;
  bool get sending => _sending;
  bool get alreadySent => _alreadySent;
  String? get reasonError => _reasonError;
  String? get descError => _descError;
  String? get error => _error;

  /// Form đang khóa (đang gửi hoặc đã khiếu nại rồi).
  bool get locked => _sending || _alreadySent;

  void select(ComplaintCategory category) {
    if (locked) return;
    _selected = category;
    _reasonError = null;
    _descError = null;
    _error = null;
    _notify();
  }

  /// Người dùng gõ lại mô tả → bỏ lỗi mô tả đang hiện.
  void clearDescriptionError() {
    if (_descError == null) return;
    _descError = null;
    _notify();
  }

  /// Kiểm đầu vào rồi gửi khiếu nại. [description] là nội dung ô mô tả (View giữ `TextEditingController`).
  Future<ComplaintSubmitResult> submit({
    required int bookingId,
    required String description,
    bool atCancel = false,
  }) async {
    if (_sending) return const ComplaintSubmitResult(ComplaintSubmitStatus.invalid);
    final category = _selected;
    if (category == null) {
      _reasonError = 'Vui lòng chọn lý do khiếu nại.';
      _notify();
      return const ComplaintSubmitResult(ComplaintSubmitStatus.invalid);
    }
    if (category == ComplaintCategory.other && description.trim().length < otherMinLength) {
      _descError = 'Vui lòng nhập mô tả cho lý do khác (ít nhất $otherMinLength ký tự).';
      _notify();
      return const ComplaintSubmitResult(ComplaintSubmitStatus.invalid);
    }
    _sending = true;
    _error = null;
    _notify();
    try {
      await _repo.submit(
        bookingId: bookingId,
        category: category,
        description: description,
        atCancel: atCancel,
      );
      _sending = false;
      _notify();
      return const ComplaintSubmitResult(ComplaintSubmitStatus.sent);
    } on ApiException catch (e) {
      _sending = false;
      if (e.isConnectionError) {
        // Giữ nguyên lý do và mô tả đang nhập.
        _notify();
        return ComplaintSubmitResult(ComplaintSubmitStatus.connectionError, e);
      }
      _alreadySent = e.isConflict;
      _error = e.isConflict ? 'Bạn đã gửi khiếu nại cho đơn này rồi, quản trị viên đang xử lý.' : e.message;
      _notify();
      return const ComplaintSubmitResult(ComplaintSubmitStatus.failed);
    } catch (_) {
      _sending = false;
      _error = 'Chưa gửi được khiếu nại. Vui lòng thử lại.';
      _notify();
      return const ComplaintSubmitResult(ComplaintSubmitStatus.failed);
    }
  }
}
