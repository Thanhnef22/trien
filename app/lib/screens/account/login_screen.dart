import 'dart:async';

import 'package:flutter/material.dart';

import '../../account/api_client.dart';
import '../../app/app_scope.dart';
import '../../widgets/controls.dart';
import 'account_form.dart';
import 'reset_password_screen.dart';
import 'verify_email_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with AccountForm {
  late final _email = TextEditingController(
    text: AppScope.of(context).account.user?.email,
  );
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() => submit((account) async {
    final entered = (email: _email.text.trim(), password: _password.text);
    try {
      await account.signIn(email: entered.email, password: entered.password);
      if (mounted) Navigator.popUntil(context, (route) => route.isFirst);
    } on ApiException catch (error) {
      if (error.code != 'email_not_verified') rethrow;
      // Mã cũ có thể đã hết hạn. Máy chủ tự bỏ qua nếu vừa gửi.
      unawaited(
        account.resendCode(entered.email).then((_) {}, onError: (_) {}),
      );
      if (mounted) {
        Navigator.push(context, VerifyEmailScreen.route(entered)).ignore();
      }
    }
  });

  @override
  Widget build(BuildContext context) => page(
    title: 'Đăng nhập',
    text: 'Buổi tập của bạn sẽ được sao lưu và hiện trên mọi máy.',
    children: [
      EmailField(_email),
      const SizedBox(height: 14),
      PasswordField(_password, onSubmitted: _signIn),
      const SizedBox(height: 22),
      PrimaryButton(
        label: busy ? 'Đang đăng nhập' : 'Đăng nhập',
        onPressed: busy ? null : _signIn,
      ),
      const SizedBox(height: 6),
      QuietButton(
        label: 'Quên mật khẩu?',
        onPressed: busy
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const ResetPasswordScreen(),
                ),
              ),
      ),
    ],
  );
}
