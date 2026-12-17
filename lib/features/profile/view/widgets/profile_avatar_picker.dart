import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:badminton_app/features/profile/view/widgets/profile_tiles.dart';
import 'package:badminton_app/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/shared/network_error.dart';

/// Ảnh đại diện của khách ở màn Tài khoản: bấm để chọn ảnh từ thư viện và tải lên máy chủ.
/// Chỉ vẽ và mở bộ chọn ảnh; kiểm ảnh, tải lên, trạng thái "đang tải" ở [ProfileViewModel].
class ProfileAvatarPicker extends StatelessWidget {
  final ProfileViewModel viewModel;
  final String initial;

  const ProfileAvatarPicker({super.key, required this.viewModel, required this.initial});

  void _toast(BuildContext context, String text) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(SnackBar(duration: kBannerDuration, content: Text(text)));
  }

  Future<void> _pick(BuildContext context) async {
    if (viewModel.uploading) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;
      final problem = viewModel.checkAvatarFile(fileName: picked.name, length: await picked.length());
      if (problem != null) {
        _toast(context, problem);
        return;
      }
      final result = await viewModel.uploadAvatar(readBytes: picked.readAsBytes, fileName: picked.name);
      if (!context.mounted) return;
      switch (result.status) {
        case AvatarUploadStatus.success:
          _toast(context, 'Đã cập nhật ảnh đại diện.');
        case AvatarUploadStatus.connectionError:
          // Đổi ảnh đại diện cần mạng (G11.I7/I12): lỗi kết nối → thẻ + banner đỏ đáy.
          handleNetworkError(context, result.error!);
        case AvatarUploadStatus.failed:
          _toast(context, result.message);
        case AvatarUploadStatus.unknown:
          _toast(context, 'Chưa đổi được ảnh đại diện. Bạn kiểm tra quyền truy cập ảnh rồi thử lại nhé.');
      }
    } catch (_) {
      _toast(context, 'Chưa đổi được ảnh đại diện. Bạn kiểm tra quyền truy cập ảnh rồi thử lại nhé.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final imageUrl = viewModel.avatarImageUrl;
        return GestureDetector(
          onTap: () => _pick(context),
          child: Stack(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: Colors.white,
                backgroundImage: imageUrl != null ? NetworkImage(imageUrl) : null,
                child: viewModel.uploading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : (imageUrl != null
                        ? null
                        : Text(
                            initial,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: profileGreen,
                            ),
                          )),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: profileGreen,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: const Icon(Icons.camera_alt, size: 12, color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
