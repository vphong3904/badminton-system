import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/features/profile/data/profile_repository.dart';
import 'package:badminton_app/features/profile/model/profile_model.dart';

/// Kết quả một lần đổi ảnh đại diện ở màn Tài khoản ([ProfileViewModel.uploadAvatar]).
enum AvatarUploadStatus {
  /// Đã đổi ảnh.
  success,

  /// Mất kết nối: View hiện thẻ + banner đỏ đáy (`error` đưa cho `handleNetworkError`).
  connectionError,

  /// Lỗi nghiệp vụ của máy chủ (`message`).
  failed,

  /// Lỗi khác (vd không đọc được ảnh): View hiện câu mặc định.
  unknown,
}

class AvatarUploadResult {
  final AvatarUploadStatus status;
  final String message;
  final Object? error;

  const AvatarUploadResult(this.status, {this.message = '', this.error});
}

/// State + logic của màn Tài khoản: ảnh đại diện hiện tại (theo phiên đăng nhập, tự cập nhật khi sửa hồ sơ
/// hoặc đổi ảnh) và đổi ảnh đại diện ngay khi chọn.
///
/// Không dùng `BuildContext`/`material`: chọn ảnh từ thư viện (`ImagePicker`), SnackBar, thẻ lỗi mạng,
/// hộp thoại đăng xuất và điều hướng do View đảm nhiệm. Thông tin hiển thị (tên, email, SĐT, đăng nhập/xuất,
/// số đơn chờ thanh toán) vẫn do `AppShell` truyền vào màn (R12 sẽ chuyển).
class ProfileViewModel extends ChangeNotifier {
  ProfileViewModel({ProfileRepository? repository}) : _repo = repository ?? const ProfileRepository() {
    CurrentSession.notifier.addListener(_onSessionChanged);
  }

  final ProfileRepository _repo;
  bool _disposed = false;
  bool _uploading = false;

  /// Đang tải ảnh đại diện lên máy chủ.
  bool get uploading => _uploading;

  /// Đường dẫn ảnh đại diện của phiên hiện tại (có thể là ảnh mặc định của máy chủ).
  String? get avatarUrl => CurrentSession.current?.avatarUrl;

  /// Có ảnh thật của người dùng (không phải ảnh mặc định / chưa có).
  bool get hasPhoto {
    final url = avatarUrl;
    return url != null && url.isNotEmpty && !url.endsWith('default-user.jpg');
  }

  /// URL đầy đủ của ảnh đại diện để hiện; null nếu chưa có ảnh thật.
  String? get avatarImageUrl => hasPhoto ? _repo.resolveFileUrl(avatarUrl!) : null;

  void _onSessionChanged() => _notify();

  @override
  void dispose() {
    _disposed = true;
    CurrentSession.notifier.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Kiểm ảnh vừa chọn (đuôi file, ≤ 5MB). Trả thông báo lỗi, hoặc null nếu dùng được.
  String? checkAvatarFile({required String fileName, required int length}) =>
      AvatarRules.check(fileName: fileName, length: length);

  /// Tải ảnh đại diện lên. [readBytes] đọc nội dung ảnh (chạy sau khi đã bật trạng thái đang tải).
  Future<AvatarUploadResult> uploadAvatar({
    required Future<Uint8List> Function() readBytes,
    required String fileName,
  }) async {
    if (_uploading) return const AvatarUploadResult(AvatarUploadStatus.unknown);
    _uploading = true;
    _notify();
    try {
      final bytes = await readBytes();
      await _repo.uploadAvatar(bytes, fileName);
      return const AvatarUploadResult(AvatarUploadStatus.success);
    } on ApiException catch (error) {
      // Đổi ảnh đại diện cần mạng (G11.I7/I12): lỗi kết nối → thẻ + banner đỏ đáy.
      if (error.isConnectionError) {
        return AvatarUploadResult(AvatarUploadStatus.connectionError, error: error);
      }
      return AvatarUploadResult(AvatarUploadStatus.failed, message: error.message);
    } catch (_) {
      return const AvatarUploadResult(AvatarUploadStatus.unknown);
    } finally {
      _uploading = false;
      _notify();
    }
  }
}
