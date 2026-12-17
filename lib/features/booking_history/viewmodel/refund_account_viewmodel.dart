import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/booking_history/data/booking_history_repository.dart';
import 'package:badminton_app/features/booking_history/model/refund_model.dart';

/// Kết quả bấm "Lưu" / "Xác nhận & hủy" của form tài khoản nhận hoàn.
enum RefundAccountSaveStatus {
  /// Kiểm đầu vào chưa đạt (lỗi hiện dưới từng ô).
  invalid,

  /// Chế độ thu thập khi hủy: trả [RefundAccountSaveResult.input] cho màn hủy gửi kèm (không gọi API).
  collected,

  /// Đã lưu lên máy chủ.
  saved,

  /// Lỗi (xem [RefundAccountViewModel.error]); dữ liệu đã nhập được giữ nguyên.
  failed,
}

class RefundAccountSaveResult {
  final RefundAccountSaveStatus status;
  final RefundAccountInput? input;

  const RefundAccountSaveResult(this.status, {this.input});
}

/// State + logic form nhập/sửa tài khoản nhận hoàn tiền (G4.7): tải danh sách ngân hàng, kiểm đầu vào giống backend
/// (số TK 6–30 chữ số sau khi bỏ dấu cách/gạch, tên chủ TK 2–100 ký tự), lưu.
/// [bookingId] = null → chế độ thu thập khi hủy đơn (không gọi API).
class RefundAccountViewModel extends SafeChangeNotifier {
  RefundAccountViewModel({required this.bookingId, BookingHistoryRepository? repository})
      : _repo = repository ?? BookingHistoryRepository.instance;

  final int? bookingId;
  final BookingHistoryRepository _repo;

  List<BankOption> banks = const [];
  BankOption? bank;
  bool loadingBanks = true;
  bool saving = false;

  /// Lỗi chung (do máy chủ báo).
  String? error;
  String? bankError;
  String? numberError;
  String? holderError;

  bool get collectOnly => bookingId == null;

  Future<void> loadBanks() async {
    final list = await _repo.fetchBanks();
    if (isDisposed) return;
    banks = list;
    loadingBanks = false;
    safeNotify();
  }

  void selectBank(BankOption? value) {
    bank = value;
    bankError = null;
    safeNotify();
  }

  void clearNumberError() {
    if (numberError == null) return;
    numberError = null;
    safeNotify();
  }

  void clearHolderError() {
    if (holderError == null) return;
    holderError = null;
    safeNotify();
  }

  bool validate(String accountNumber, String holderName) {
    String? nextBank;
    String? nextNumber;
    String? nextHolder;
    if (bank == null) nextBank = 'Vui lòng chọn ngân hàng.';
    final number = accountNumber.replaceAll(RegExp(r'[\s-]'), '');
    if (number.isEmpty) {
      nextNumber = 'Vui lòng nhập số tài khoản.';
    } else if (!RegExp(r'^\d{6,30}$').hasMatch(number)) {
      nextNumber = 'Số tài khoản chỉ gồm 6–30 chữ số.';
    }
    final holder = holderName.trim();
    if (holder.length < 2) {
      nextHolder = 'Vui lòng nhập tên chủ tài khoản.';
    } else if (holder.length > 100) {
      nextHolder = 'Tên chủ tài khoản tối đa 100 ký tự.';
    }
    bankError = nextBank;
    numberError = nextNumber;
    holderError = nextHolder;
    error = null;
    safeNotify();
    return nextBank == null && nextNumber == null && nextHolder == null;
  }

  Future<RefundAccountSaveResult> save({required String accountNumber, required String holderName}) async {
    if (!validate(accountNumber, holderName)) {
      return const RefundAccountSaveResult(RefundAccountSaveStatus.invalid);
    }
    final id = bookingId;
    final selected = bank!;
    if (id == null) {
      return RefundAccountSaveResult(
        RefundAccountSaveStatus.collected,
        input: RefundAccountInput(bank: selected, accountNumber: accountNumber, holderName: holderName),
      );
    }
    saving = true;
    error = null;
    safeNotify();
    try {
      await _repo.updateRefundAccount(id, bank: selected, accountNumber: accountNumber, holderName: holderName);
      return const RefundAccountSaveResult(RefundAccountSaveStatus.saved);
    } on ApiException catch (e) {
      saving = false;
      // Lỗi kết nối: hiện đúng hai thông điệp chuẩn (tiêu đề + mô tả), dữ liệu đã nhập được giữ nguyên.
      error = e.isConnectionError ? '${e.networkTitle}\n${e.networkDescription}' : e.message;
    } catch (_) {
      saving = false;
      error = 'Chưa lưu được tài khoản. Vui lòng thử lại.';
    }
    safeNotify();
    return const RefundAccountSaveResult(RefundAccountSaveStatus.failed);
  }
}
