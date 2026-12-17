import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/utils/validators.dart';
import 'package:badminton_app/features/profile/data/profile_repository.dart';

/// Ba ô mật khẩu của màn Đổi mật khẩu (để bật/tắt hiện từng ô).
enum PasswordField { current, newPassword, confirm }

/// Kết quả một lần bấm "Đổi mật khẩu" ([ChangePasswordViewModel.submit]).
enum ChangePasswordStatus {
  /// Đã đổi: View báo "Đổi mật khẩu thành công." rồi đóng màn.
  success,

  /// Chưa hợp lệ hoặc lỗi nghiệp vụ: nội dung ở `ChangePasswordViewModel.error`.
  failed,

  /// Mất kết nối: View hiện thẻ + banner đỏ đáy với nút Thử lại, giữ nguyên dữ liệu đang nhập (G11.I7).
  connectionError,
}

class ChangePasswordResult {
  final ChangePasswordStatus status;

  /// Lỗi gốc khi [status] = `connectionError` (đưa cho `handleNetworkError`).
  final Object? error;

  const ChangePasswordResult(this.status, [this.error]);
}

/// State + logic của màn Đổi mật khẩu: hiện/ẩn từng ô, kiểm đầu vào theo `05-validation.md`, gửi đổi.
///
/// Văn bản các ô do View giữ (`TextEditingController`) và truyền vào [submit]/[isDirty].
/// Không dùng `BuildContext`/`material`: hộp thoại "Bỏ thay đổi?", SnackBar, thẻ lỗi mạng, điều hướng do View lo.
class ChangePasswordViewModel extends ChangeNotifier {
  ChangePasswordViewModel({ProfileRepository? repository}) : _repo = repository ?? const ProfileRepository();

  final ProfileRepository _repo;
  bool _disposed = false;

  bool _saving = false;
  String? _error;
  final Set<PasswordField> _shown = {};

  bool get saving => _saving;
  String? get error => _error;

  /// Ô [field] đang hiện chữ (không che).
  bool isShown(PasswordField field) => _shown.contains(field);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void toggleShown(PasswordField field) {
    if (!_shown.remove(field)) _shown.add(field);
    _notify();
  }

  /// Đã nhập gì đó (thoát màn sẽ mất dữ liệu).
  bool isDirty({required String current, required String newPassword, required String confirm}) =>
      current.isNotEmpty || newPassword.isNotEmpty || confirm.isNotEmpty;

  Future<ChangePasswordResult> submit({
    required String current,
    required String newPassword,
    required String confirm,
  }) async {
    if (_saving) return const ChangePasswordResult(ChangePasswordStatus.failed);

    final problem = _validate(current, newPassword, confirm);
    if (problem != null) {
      _error = problem;
      _notify();
      return const ChangePasswordResult(ChangePasswordStatus.failed);
    }
    if (!_repo.isSignedIn) {
      _error = 'Vui lòng đăng nhập để đổi mật khẩu.';
      _notify();
      return const ChangePasswordResult(ChangePasswordStatus.failed);
    }

    _saving = true;
    _error = null;
    _notify();

    try {
      await _repo.changePassword(oldPassword: current, newPassword: newPassword);
      _saving = false;
      _notify();
      return const ChangePasswordResult(ChangePasswordStatus.success);
    } on ApiException catch (error) {
      _saving = false;
      if (error.isConnectionError) {
        _notify();
        return ChangePasswordResult(ChangePasswordStatus.connectionError, error);
      }
      _error = error.message;
      _notify();
      return const ChangePasswordResult(ChangePasswordStatus.failed);
    } catch (_) {
      _saving = false;
      _error = 'Không thể đổi mật khẩu. Vui lòng thử lại.';
      _notify();
      return const ChangePasswordResult(ChangePasswordStatus.failed);
    }
  }

  String? _validate(String current, String newPassword, String confirm) {
    if (current.isEmpty) return 'Vui lòng nhập mật khẩu hiện tại.';
    final newProblem = Validators.newPassword(newPassword);
    if (newProblem != null) return 'Mật khẩu mới: ${newProblem.toLowerCase()}';
    if (newPassword == current) return 'Mật khẩu mới phải khác mật khẩu hiện tại.';
    if (newPassword != confirm) return 'Xác nhận mật khẩu không khớp.';
    return null;
  }
}
