import 'package:flutter/material.dart';

import '../../widgets/controls.dart';
import 'account_form.dart';

/// Hai bước trên một màn hình: xin mã qua email, rồi nhập mã và mật khẩu mới.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen>
    with AccountForm {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _codeSent = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _send() => submit((account) async {
    await account.sendPasswordReset(_email.text.trim());
    if (mounted) setState(() => _codeSent = true);
  });

  Future<void> _reset() => submit((account) async {
    await account.resetPassword(
      email: _email.text.trim(),
      code: _code.text,
      password: _password.text,
    );
    if (!mounted) return;
    tell(context, 'Đã đổi mật khẩu. Hãy đăng nhập bằng mật khẩu mới.');
    Navigator.pop(context);
  });

  @override
  Widget build(BuildContext context) => page(
    title: 'Đặt lại mật khẩu',
    text: _codeSent
        ? 'Nếu ${_email.text.trim()} có tài khoản, mã 6 số đã được gửi tới '
              'đó. Đổi xong, mọi máy phải đăng nhập lại.'
        : 'Nhập email để nhận mã đặt lại mật khẩu.',
    children: _codeSent
        ? [
            CodeField(_code),
            const SizedBox(height: 14),
            PasswordField(
              _password,
              label: 'Mật khẩu mới',
              isNew: true,
              onSubmitted: _reset,
            ),
            const SizedBox(height: 22),
            PrimaryButton(
              label: busy ? 'Đang đổi' : 'Đổi mật khẩu',
              onPressed: busy ? null : _reset,
            ),
            const SizedBox(height: 6),
            QuietButton(
              label: 'Đổi email hoặc xin mã mới',
              onPressed: busy ? null : () => setState(() => _codeSent = false),
            ),
          ]
        : [
            EmailField(_email),
            const SizedBox(height: 22),
            PrimaryButton(
              label: busy ? 'Đang gửi' : 'Gửi mã',
              onPressed: busy ? null : _send,
            ),
          ],
  );
}
