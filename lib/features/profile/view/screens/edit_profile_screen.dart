import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:badminton_app/features/profile/viewmodel/edit_profile_viewmodel.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/shared/confirm_dialog.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/user_avatar.dart';
import 'package:badminton_app/shared/widgets/gender_form_field.dart';

const _green = Color(0xFF2FA672);

/// Chỉnh sửa hồ sơ, lưu lên máy chủ. Trả về `true` khi lưu thành công.
/// Chỉ vẽ giao diện; kiểm đầu vào, phát hiện thay đổi và lưu ở [EditProfileViewModel].
class EditProfileScreen extends StatefulWidget {
  final String initialName;
  final String initialPhone;
  final String initialEmail;

  /// 'male' | 'female' | null. Không truyền thì lấy từ phiên đăng nhập hiện tại.
  final String? initialGender;

  const EditProfileScreen({
    super.key,
    this.initialName = '',
    this.initialPhone = '',
    this.initialEmail = '',
    this.initialGender,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController name;
  late final TextEditingController phone;
  late final TextEditingController email;
  late final EditProfileViewModel _vm;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.initialName);
    phone = TextEditingController(text: widget.initialPhone);
    email = TextEditingController(text: widget.initialEmail);
    _vm = EditProfileViewModel(
      initialName: widget.initialName,
      initialPhone: widget.initialPhone,
      initialEmail: widget.initialEmail,
      initialGender: widget.initialGender,
    );
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    email.dispose();
    _vm.dispose();
    super.dispose();
  }

  bool get _dirty => _vm.isDirty(name: name.text, phone: phone.text, email: email.text);

  /// Bấm vào avatar: chọn ảnh từ thư viện, xem trước ngay (JPG/PNG/WEBP, tối đa 5MB).
  Future<void> _pickAvatar() async {
    if (_vm.saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;
      if (!_vm.acceptAvatarFile(fileName: picked.name, length: await picked.length())) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      _vm.setPickedAvatar(bytes, picked.name);
    } catch (_) {
      if (!mounted) return;
      _vm.reportAvatarPickFailed();
    }
  }

  Future<void> _confirmDiscard() async {
    if (_vm.saving) return;
    final leave = await showConfirmDialog(
      context,
      title: 'Bỏ thay đổi?',
      message: 'Bạn đã sửa hồ sơ nhưng chưa lưu. Thoát bây giờ sẽ mất các thay đổi này.',
      confirmLabel: 'Bỏ thay đổi',
      cancelLabel: 'Tiếp tục sửa',
    );
    if (leave && mounted) Navigator.pop(context, false);
  }

  Future<void> _save() async {
    if (_vm.saving) return;
    final result = await _vm.save(name: name.text, phone: phone.text, email: email.text);
    if (!mounted) return;
    switch (result.status) {
      case EditProfileStatus.unchanged:
        Navigator.pop(context, false);
      case EditProfileStatus.saved:
        ScaffoldMessenger.of(context).showSingleSnackBar(
          const SnackBar(duration: kBannerDuration, content: Text('Đã lưu hồ sơ.')),
        );
        Navigator.pop(context, true);
      case EditProfileStatus.connectionError:
        // Sửa hồ sơ cần mạng: thẻ thông báo + banner đỏ đáy, giữ nguyên dữ liệu đang nhập (G11.I7).
        handleNetworkError(context, result.error!, onRetry: _save);
      case EditProfileStatus.failed:
        break; // lỗi đã hiện ở _vm.error
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([name, phone, email, _vm]),
      builder: (context, child) => PopScope(
        canPop: !_dirty && !_vm.saving,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _confirmDiscard();
        },
        child: child!,
      ),
      // Scaffold chỉ dựng lại khi ViewModel đổi (không dựng lại theo từng ký tự gõ).
      child: ListenableBuilder(listenable: _vm, builder: (context, _) => _buildScaffold()),
    );
  }

  Widget _buildScaffold() {
    final saving = _vm.saving;
    final avatarBytes = _vm.avatarBytes;
    final error = _vm.error;
    return Scaffold(
      appBar: AppBar(title: const Text('Chỉnh sửa hồ sơ')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Ảnh đại diện thật của khách (không phải icon): bấm vào ảnh để đổi
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: saving ? null : _pickAvatar,
                  child: Semantics(
                    button: true,
                    label: 'Đổi ảnh đại diện',
                    child: Stack(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: _green.withValues(alpha: 0.25),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: UserAvatar(
                            url: _vm.currentAvatarUrl,
                            name: name.text.isNotEmpty ? name.text : widget.initialName,
                            radius: 52,
                            previewBytes: avatarBytes,
                          ),
                        ),
                        Positioned(
                          right: 2,
                          bottom: 2,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: _green,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                            ),
                            child: const Icon(Icons.camera_alt, size: 17, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  avatarBytes != null
                      ? 'Đã chọn ảnh mới — bấm "Lưu thay đổi" để cập nhật'
                      : 'Bấm vào ảnh để đổi ảnh đại diện',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: avatarBytes != null ? FontWeight.w600 : FontWeight.normal,
                    color: avatarBytes != null ? _green : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Họ và tên',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Số điện thoại',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          GenderFormField(
            initialValue: _vm.gender,
            required: false,
            onChanged: _vm.setGender,
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: saving ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: _green),
            child: saving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Lưu thay đổi'),
          ),
        ],
      ),
    );
  }
}
