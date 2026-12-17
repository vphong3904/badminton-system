import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/validators.dart';
import 'package:badminton_app/features/auth/view/auth_flow.dart';
import 'package:badminton_app/features/auth/view/widgets/auth_header.dart';
import 'package:badminton_app/features/auth/view/widgets/auth_submit_button.dart';
import 'package:badminton_app/features/auth/view/widgets/auth_text_field.dart';
import 'package:badminton_app/features/auth/viewmodel/login_viewmodel.dart';

/// Màn ĐĂNG NHẬP (email + mật khẩu). Chỉ vẽ giao diện; state và logic ở [LoginViewModel].
/// Lỗi hiển thị theo docs/agent/features/auth/rules.md.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  late final LoginViewModel _vm;

  static const Color green = Color(0xFF2FA672);

  @override
  void initState() {
    super.initState();
    _vm = LoginViewModel();
  }

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    _vm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_vm.submitting) return;
    if (_vm.rejectIfLocked()) return;

    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    final outcome = await _vm.submit(
      account: _accountController.text.trim().toLowerCase(),
      password: _passwordController.text,
    );
    if (!mounted) return;
    if (outcome.clearPassword) _passwordController.clear();
    final result = outcome.result;
    if (result != null) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F9F4),
      appBar: AppBar(
        title: const Text('Đăng nhập'),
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
                    title: 'CHÀO MỪNG TRỞ LẠI',
                    subtitle: 'Đăng nhập để tiếp tục sử dụng dịch vụ.',
                  ),
                  AuthTextField(
                    controller: _accountController,
                    label: 'Email',
                    icon: Icons.account_circle_outlined,
                    keyboardType: TextInputType.emailAddress,
                    maxLength: 120,
                    formatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                    validator: Validators.email,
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
                    maxLength: 72,
                    validator: Validators.loginPassword,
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
                    label: 'ĐĂNG NHẬP',
                    submitting: _vm.submitting,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(AuthSwitch.toRegister),
                    child: const Text(
                      'Chưa có tài khoản? Đăng ký',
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
