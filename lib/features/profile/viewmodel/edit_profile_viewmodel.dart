import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/utils/phone_utils.dart';
import 'package:badminton_app/core/utils/validators.dart';
import 'package:badminton_app/features/profile/data/profile_repository.dart';
import 'package:badminton_app/features/profile/model/profile_model.dart';

/// Kết quả một lần bấm "Lưu thay đổi" ([EditProfileViewModel.save]).
enum EditProfileStatus {
  /// Đã lưu: View báo "Đã lưu hồ sơ." rồi đóng màn trả `true`.
  saved,

  /// Không đổi gì: View đóng màn trả `false`, không gọi máy chủ.
  unchanged,

  /// Đầu vào chưa hợp lệ hoặc lỗi nghiệp vụ: nội dung ở `EditProfileViewModel.error`.
  failed,

  /// Mất kết nối: View hiện thẻ + banner đỏ đáy với nút Thử lại, giữ nguyên dữ liệu đang nhập (G11.I7).
  connectionError,
}

class EditProfileResult {
  final EditProfileStatus status;

  /// Lỗi gốc khi [status] = `connectionError` (đưa cho `handleNetworkError`).
  final Object? error;

  const EditProfileResult(this.status, [this.error]);
}

/// State + logic của màn Chỉnh sửa hồ sơ: giá trị ban đầu, giới tính, ảnh đại diện mới (chỉ gửi khi lưu),
/// phát hiện thay đổi, kiểm đầu vào và lưu.
///
/// Văn bản các ô nhập do View giữ (`TextEditingController`) và truyền vào khi gọi [isDirty]/[save].
/// Không dùng `BuildContext`/`material`: hộp thoại "Bỏ thay đổi?", SnackBar, thẻ lỗi mạng, điều hướng do View lo.
class EditProfileViewModel extends ChangeNotifier {
  EditProfileViewModel({
    required this.initialName,
    required this.initialPhone,
    required this.initialEmail,
    String? initialGender,
    ProfileRepository? repository,
  })  : _repo = repository ?? const ProfileRepository(),
        _initialGender = initialGender ?? CurrentSession.current?.gender {
    _gender = _initialGender;
  }

  final String initialName;
  final String initialPhone;
  final String initialEmail;

  final ProfileRepository _repo;
  final String? _initialGender; // 'male' | 'female' | null
  bool _disposed = false;

  late String? _gender;
  bool _saving = false;
  String? _error;

  // Ảnh đại diện mới vừa chọn (chưa tải lên): chỉ gửi lên máy chủ khi bấm "Lưu thay đổi".
  Uint8List? _avatarBytes;
  String _avatarName = 'avatar.jpg';

  String? get gender => _gender;
  bool get saving => _saving;
  String? get error => _error;
  Uint8List? get avatarBytes => _avatarBytes;

  /// Đường dẫn ảnh đại diện hiện tại của phiên (hiện khi chưa chọn ảnh mới).
  String? get currentAvatarUrl => CurrentSession.current?.avatarUrl;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setGender(String? value) {
    _gender = value;
    _notify();
  }

  /// Kiểm ảnh vừa chọn (đuôi file, ≤ 5MB): lỗi thì hiện ở [error] và trả `false`.
  bool acceptAvatarFile({required String fileName, required int length}) {
    final problem = AvatarRules.check(fileName: fileName, length: length);
    if (problem != null) {
      _error = problem;
      _notify();
      return false;
    }
    return true;
  }

  /// Giữ ảnh đại diện mới để xem trước; chỉ gửi lên máy chủ khi [save].
  void setPickedAvatar(Uint8List bytes, String fileName) {
    _avatarBytes = bytes;
    _avatarName = fileName;
    _error = null;
    _notify();
  }

  /// Không mở/đọc được ảnh (thường do thiếu quyền truy cập ảnh).
  void reportAvatarPickFailed() {
    _error = AvatarRules.pickFailed;
    _notify();
  }

  bool _infoChanged(String name, String phone, String email) =>
      name.trim() != initialName.trim() ||
      PhoneUtils.normalize(phone) != PhoneUtils.normalize(initialPhone) ||
      email.trim().toLowerCase() != initialEmail.trim().toLowerCase() ||
      _gender != _initialGender;

  /// Có thay đổi chưa lưu (thông tin, giới tính hoặc ảnh mới).
  bool isDirty({required String name, required String phone, required String email}) =>
      _infoChanged(name, phone, email) || _avatarBytes != null;

  /// Kiểm đầu vào rồi lưu. Số điện thoại giữ nguyên thì chỉ cần hợp lệ như tài khoản cũ cho phép;
  /// đổi số thì phải là số di động (khớp backend `capNhatThongTin`).
  Future<EditProfileResult> save({required String name, required String phone, required String email}) async {
    if (_saving) return const EditProfileResult(EditProfileStatus.failed);

    final problem = Validators.fullName(name) ??
        (PhoneUtils.normalize(phone) == PhoneUtils.normalize(initialPhone)
            ? Validators.phone(phone)
            : Validators.mobilePhone(phone)) ??
        Validators.email(email);
    if (problem != null) {
      _error = problem;
      _notify();
      return const EditProfileResult(EditProfileStatus.failed);
    }

    // Không đổi gì thì khỏi gọi máy chủ.
    if (!isDirty(name: name, phone: phone, email: email)) {
      return const EditProfileResult(EditProfileStatus.unchanged);
    }

    _saving = true;
    _error = null;
    _notify();

    try {
      if (_infoChanged(name, phone, email)) {
        await _repo.updateProfile(fullName: name, phone: phone, email: email, gender: _gender);
      }
      // Ảnh đại diện mới (nếu có) tải lên sau khi thông tin đã lưu; lỗi ở đây vẫn giữ thông tin vừa lưu.
      final avatar = _avatarBytes;
      if (avatar != null) {
        await _repo.uploadAvatar(avatar, _avatarName);
      }
      _saving = false;
      _notify();
      return const EditProfileResult(EditProfileStatus.saved);
    } on ApiException catch (error) {
      _saving = false;
      if (error.isConnectionError) {
        _notify();
        return EditProfileResult(EditProfileStatus.connectionError, error);
      }
      _error = error.code == 'EMAIL_EXISTS' ? 'Email này đã được đăng ký. Hãy dùng email khác.' : error.message;
      _notify();
      return const EditProfileResult(EditProfileStatus.failed);
    } catch (_) {
      _saving = false;
      _error = 'Không thể lưu hồ sơ. Vui lòng thử lại.';
      _notify();
      return const EditProfileResult(EditProfileStatus.failed);
    }
  }
}
