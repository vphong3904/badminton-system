import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/validators.dart';
import 'package:badminton_app/features/auth/view/auth_flow.dart';
import 'package:badminton_app/features/auth/view/widgets/auth_header.dart';
import 'package:badminton_app/features/auth/view/widgets/auth_submit_button.dart';
import 'package:badminton_app/features/auth/view/widgets/auth_text_field.dart';
import 'package:badminton_app/features/auth/view/widgets/password_strength_bar.dart';
import 'package:badminton_app/features/auth/viewmodel/register_viewmodel.dart';
import 'package:badminton_app/shared/widgets/gender_form_field.dart';

/// Màn ĐĂNG KÝ tài khoản khách hàng. Chỉ vẽ giao diện; state và logic ở [RegisterViewModel].
/// Lỗi hiển thị theo docs/agent/features/auth/rules.md.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  late final RegisterViewModel _vm;

  static const Color green = Color(0xFF2FA672);

  @override
  void initState() {
    super.initState();
    _vm = RegisterViewModel();
    // Sửa lại ô nào thì bỏ lỗi do máy chủ báo ở ô đó.
    _emailController.addListener(_vm.clearEmailServerError);
  }

  @override
  void dispose() {
    _emailController.removeListener(_vm.clearEmailServerError);
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _vm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_vm.submitting) return;

    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    final outcome = await _vm.submit(
      fullName: _nameController.text,
      phone: _phoneController.text,
      email: _emailController.text.trim().toLowerCase(),
      password: _passwordController.text,
    );
    if (!mounted) return;
    if (outcome.emailRejected) _formKey.currentState?.validate();
    final result = outcome.result;
    if (result != null) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F9F4),
      appBar: AppBar(
        title: const Text('Đăng ký tài khoản'),
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.ink,
        elevation: 0,
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: ListenableBuilder(
              listenable: _vm,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AuthHeader(
                    title: 'TẠO TÀI KHOẢN',
                    subtitle: 'Đăng ký để bắt đầu đặt sân cầu lông.',
                  ),
                  AuthTextField(
                    controller: _nameController,
                    label: 'Họ và tên',
                    icon: Icons.person_outline,
                    validator: Validators.fullName,
                    maxLength: 100,
                  ),
                  const SizedBox(height: 14),
                  GenderFormField(
                    initialValue: _vm.gender,
                    onChanged: _vm.setGender,
                  ),
                  const SizedBox(height: 14),
                  AuthTextField(
                    controller: _phoneController,
                    label: 'Số điện thoại',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
                    validator: Validators.mobilePhone,
                  ),
                  const SizedBox(height: 14),
                  AuthTextField(
                    controller: _emailController,
                    label: 'Email',
                    icon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                    maxLength: 120,
                    formatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                    validator: _vm.validateEmail,
                  ),
                  const SizedBox(height: 14),
                  AuthTextField(
                    controller: _passwordController,
                    label: 'Mật khẩu',
                    icon: Icons.lock_outline,
                    obscureText: _vm.hidePassword,
                    suffixIcon: IconButton(
                      onPressed: _vm.togglePasswordVisibility,
                      icon: Icon(
                        _vm.hidePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                    maxLength: 64,
                    onChanged: _vm.onPasswordChanged,
                    validator: Validators.newPassword,
                  ),
                  const SizedBox(height: 8),
                  PasswordStrengthBar(strength: _vm.passwordStrength),
                  const SizedBox(height: 14),
                  AuthTextField(
                    controller: _confirmController,
                    label: 'Xác nhận mật khẩu',
                    icon: Icons.lock_reset,
                    obscureText: _vm.hideConfirm,
                    suffixIcon: IconButton(
                      onPressed: _vm.toggleConfirmVisibility,
                      icon: Icon(
                        _vm.hideConfirm
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                    maxLength: 64,
                    validator: (value) =>
                        Validators.confirmPassword(value, _passwordController.text),
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    activeColor: AppTheme.primaryColor,
                    value: _vm.agreedTerms,
                    onChanged: (v) => _vm.setAgreedTerms(v ?? false),
                    title: const Text(
                      'Tôi đồng ý Điều khoản sử dụng và Chính sách bảo mật.',
                      style: TextStyle(fontSize: 13, color: AppTheme.hintGrey),
                    ),
                  ),
                  if (_vm.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _vm.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 24),
                  AuthSubmitButton(
                    label: 'ĐĂNG KÝ',
                    submitting: _vm.submitting,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(AuthSwitch.toLogin),
                    child: const Text(
                      'Đã có tài khoản? Đăng nhập',
                      style: TextStyle(color: green, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
