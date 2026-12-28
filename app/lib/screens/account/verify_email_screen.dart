import 'package:flutter/material.dart';

import '../../widgets/controls.dart';
import 'account_form.dart';

/// Thông tin vừa nhập ở màn hình trước. API cần cả mật khẩu lẫn mã.
typedef PendingAccount = ({String email, String password});

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen(this.pending, {super.key});

  final PendingAccount pending;

  static Route<void> route(PendingAccount pending) =>
      MaterialPageRoute(builder: (_) => VerifyEmailScreen(pending));

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen>
    with AccountForm {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() => submit((account) async {
    await account.verifyEmail(
      email: widget.pending.email,
      password: widget.pending.password,
      code: _code.text,
    );
    if (mounted) Navigator.popUntil(context, (route) => route.isFirst);
  });

  Future<void> _resend() => submit(validate: false, (account) async {
    await account.resendCode(widget.pending.email);
    if (mounted) {
      tell(context, 'Đã xin mã mới. Mỗi lần gửi cách nhau 60 giây.');
    }
  });

  @override
  Widget build(BuildContext context) => page(
    title: 'Xác minh email',
    text:
        'Nhập mã trong thư gửi tới ${widget.pending.email}. Mã dùng được '
        'trong 10 phút. Không thấy thư thì hãy xem mục thư rác. Nếu email này '
        'đã có tài khoản, hãy quay lại và đăng nhập.',
    children: [
      CodeField(_code, onSubmitted: _verify),
      const SizedBox(height: 22),
      PrimaryButton(
        label: busy ? 'Đang gửi' : 'Xác minh',
        onPressed: busy ? null : _verify,
      ),
      const SizedBox(height: 6),
      QuietButton(label: 'Gửi lại mã', onPressed: busy ? null : _resend),
    ],
  );
}
