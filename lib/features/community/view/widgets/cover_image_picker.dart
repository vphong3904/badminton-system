import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart' show communityFileUrl;
import 'package:badminton_app/features/community/viewmodel/cover_image_controller.dart';

/// Ô chọn ảnh có xem trước ngay (ảnh chưa gửi lên server).
class CoverImagePicker extends StatelessWidget {
  final CoverImageController controller;
  final String label;
  final double aspectRatio;
  final bool disabled;
  final void Function(String message)? onError;

  const CoverImagePicker({
    super.key,
    required this.controller,
    this.label = 'Ảnh bìa (không bắt buộc)',
    this.aspectRatio = 16 / 9,
    this.disabled = false,
    this.onError,
  });

  Future<void> _pick() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final name = picked.name.toLowerCase();
      if (!(name.endsWith('.jpg') ||
          name.endsWith('.jpeg') ||
          name.endsWith('.png') ||
          name.endsWith('.webp'))) {
        onError?.call('Chỉ nhận ảnh JPG, PNG, WEBP.');
        return;
      }
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        onError?.call('Ảnh tối đa 5MB.');
        return;
      }
      controller.setLocal(bytes, picked.name);
    } catch (_) {
      onError?.call('Không mở được thư viện ảnh. Kiểm tra quyền truy cập ảnh.');
    }
  }

  Widget _image() {
    final bytes = controller.localBytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: BoxFit.cover, width: double.infinity);
    }
    return Image.network(
      communityFileUrl(controller.remotePath)!,
      fit: BoxFit.cover,
      width: double.infinity,
      errorBuilder: (_, _, _) => const Center(
        child: Icon(Icons.broken_image_outlined, color: AppTheme.hintGrey, size: 36),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final has = controller.hasImage;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: AppTheme.hintGrey,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: aspectRatio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Material(
                  color: AppTheme.mintSoft,
                  child: InkWell(
                    onTap: disabled ? null : _pick,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (has)
                          _image()
                        else
                          const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_photo_alternate_outlined,
                                  size: 38, color: AppTheme.primaryColor),
                              SizedBox(height: 6),
                              Text(
                                'Chạm để chọn ảnh từ thư viện',
                                style: TextStyle(color: AppTheme.hintGrey, fontSize: 13),
                              ),
                            ],
                          ),
                        if (has)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Row(
                              children: [
                                _MiniAction(
                                  icon: Icons.edit_outlined,
                                  tooltip: 'Đổi ảnh',
                                  onTap: disabled ? null : _pick,
                                ),
                                const SizedBox(width: 8),
                                _MiniAction(
                                  icon: Icons.close_rounded,
                                  tooltip: 'Bỏ ảnh',
                                  onTap: disabled ? null : controller.clear,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (controller.localBytes != null)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Ảnh được lưu trên máy và chỉ tải lên khi bạn bấm Lưu.',
                  style: TextStyle(color: AppTheme.hintGrey, fontSize: 12),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MiniAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  const _MiniAction({required this.icon, required this.tooltip, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black54,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
        ),
      ),
    );
  }
}
