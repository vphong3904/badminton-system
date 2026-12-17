import 'package:flutter/material.dart';

import 'package:badminton_app/features/profile/viewmodel/change_password_viewmodel.dart';
import 'package:badminton_app/shared/app_snack.dart';
import 'package:badminton_app/shared/confirm_dialog.dart';
import 'package:badminton_app/shared/network_error.dart';

const _green = Color(0xFF2FA672);

/// Đổi mật khẩu qua API `/tai-khoan/doi-mat-khau`.
/// Chỉ vẽ giao diện; kiểm đầu vào và gửi đổi ở [ChangePasswordViewModel].
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  late final ChangePasswordViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = ChangePasswordViewModel();
  }

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    _vm.dispose();
    super.dispose();
  }

  bool get _dirty => _vm.isDirty(current: _old.text, newPassword: _new.text, confirm: _confirm.text);

  Future<void> _confirmDiscard() async {
    if (_vm.saving) return;
    final leave = await showConfirmDialog(
      context,
      title: 'Bỏ thay đổi?',
      message: 'Bạn đã nhập mật khẩu nhưng chưa lưu. Thoát bây giờ sẽ mất dữ liệu đã nhập.',
      confirmLabel: 'Thoát',
      cancelLabel: 'Tiếp tục nhập',
    );
    if (leave && mounted) Navigator.pop(context);
  }

  Future<void> _submit() async {
    if (_vm.saving) return;
    final result = await _vm.submit(current: _old.text, newPassword: _new.text, confirm: _confirm.text);
    if (!mounted) return;
    switch (result.status) {
      case ChangePasswordStatus.success:
        ScaffoldMessenger.of(context).showSingleSnackBar(
          const SnackBar(duration: kBannerDuration, content: Text('Đổi mật khẩu thành công.')),
        );
        Navigator.pop(context);
      case ChangePasswordStatus.connectionError:
        // Đổi mật khẩu cần mạng: thẻ thông báo + banner đỏ đáy, giữ nguyên dữ liệu đang nhập (G11.I7).
        handleNetworkError(context, result.error!, onRetry: _submit);
      case ChangePasswordStatus.failed:
        break; // lỗi đã hiện ở _vm.error
    }
  }

  Widget _field(TextEditingController controller, PasswordField field, String label) {
    final shown = _vm.isShown(field);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        obscureText: !shown,
        maxLength: 64,
        decoration: InputDecoration(
          labelText: label,
          counterText: '',
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            onPressed: () => _vm.toggleShown(field),
            icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_old, _new, _confirm, _vm]),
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
    final error = _vm.error;
    return Scaffold(
      appBar: AppBar(title: const Text('Đổi mật khẩu')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _field(_old, PasswordField.current, 'Mật khẩu hiện tại'),
          _field(_new, PasswordField.newPassword, 'Mật khẩu mới'),
          _field(_confirm, PasswordField.confirm, 'Xác nhận mật khẩu mới'),
          if (error != null) ...[
            Text(error, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: saving ? null : _submit,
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
                : const Text('Đổi mật khẩu'),
          ),
        ],
      ),
    );
  }
}
