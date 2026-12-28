import 'package:flutter/material.dart';

import '../../widgets/controls.dart';
import 'account_form.dart';
import 'verify_email_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with AccountForm {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _register() => submit((account) async {
    final entered = (email: _email.text.trim(), password: _password.text);
    await account.register(
      email: entered.email,
      password: entered.password,
      displayName: oneLine(_name.text),
    );
    if (mounted) {
      Navigator.push(context, VerifyEmailScreen.route(entered)).ignore();
    }
  });

  String? _validateName(String? value) {
    final length = oneLine(value ?? '').length;
    if (length == 0) return 'Hãy nhập tên hiển thị.';
    return length > maxDisplayNameLength
        ? 'Tên tối đa $maxDisplayNameLength ký tự.'
        : null;
  }

  @override
  Widget build(BuildContext context) => page(
    title: 'Tạo tài khoản',
    text: 'Để sao lưu buổi tập và so thành tích trên các đoạn đường.',
    children: [
      TextFormField(
        controller: _name,
        validator: _validateName,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.nickname],
        decoration: const InputDecoration(
          labelText: 'Tên hiển thị',
          helperText:
              'Tên này hiện trên bảng xếp hạng. Không cần dùng tên thật.',
          helperMaxLines: 3,
        ),
      ),
      const SizedBox(height: 14),
      EmailField(_email),
      const SizedBox(height: 14),
      PasswordField(_password, isNew: true, onSubmitted: _register),
      const SizedBox(height: 22),
      PrimaryButton(
        label: busy ? 'Đang tạo' : 'Tạo tài khoản',
        onPressed: busy ? null : _register,
      ),
    ],
  );
}
