import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../account/account_controller.dart';
import '../../account/account_errors.dart';
import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../widgets/controls.dart';
import '../../widgets/sky.dart';

const maxDisplayNameLength = 40;

/// Phần chung của các màn hình tài khoản: kiểm tra ô nhập, chờ, báo lỗi.
mixin AccountForm<T extends StatefulWidget> on State<T> {
  final _form = GlobalKey<FormState>();
  bool busy = false;

  Future<void> submit(
    Future<void> Function(AccountController account) action, {
    bool validate = true,
  }) async {
    if (busy || (validate && !_form.currentState!.validate())) return;
    setState(() => busy = true);
    try {
      await action(AppScope.of(context).account);
    } on Object catch (error) {
      if (mounted) tell(context, accountError(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget page({
    required String title,
    required String text,
    required List<Widget> children,
  }) {
    final colors = TrienColors.of(context);
    return Scaffold(
      body: Sky(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              TrienSpace.margin,
              8,
              TrienSpace.margin,
              24,
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: RoundButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Quay lại',
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: TrienText.screenTitle.copyWith(color: colors.ink),
              ),
              const SizedBox(height: 6),
              Text(
                text,
                style: TrienText.caption.copyWith(
                  color: colors.secondary,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 18),
              Panel(
                child: AutofillGroup(
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EmailField extends StatelessWidget {
  const EmailField(this.controller, {super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.emailAddress,
    autocorrect: false,
    autofillHints: const [AutofillHints.email],
    textInputAction: TextInputAction.next,
    decoration: const InputDecoration(labelText: 'Email'),
    validator: (value) =>
        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value?.trim() ?? '')
        ? null
        : 'Email không hợp lệ.',
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField(
    this.controller, {
    required this.onSubmitted,
    this.label = 'Mật khẩu',
    this.isNew = false,
    super.key,
  });

  final TextEditingController controller;
  final VoidCallback onSubmitted;
  final String label;

  /// Mật khẩu đang đặt, nên phải đủ dài.
  final bool isNew;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  String? _validate(String? value) {
    final length = value?.length ?? 0;
    if (length == 0) return 'Hãy nhập mật khẩu.';
    if (!widget.isNew) return null;
    if (length < 8) return 'Mật khẩu cần ít nhất 8 ký tự.';
    return length > 128 ? 'Mật khẩu tối đa 128 ký tự.' : null;
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: !_visible,
    autofillHints: [
      widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
    ],
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.isNew ? 'Ít nhất 8 ký tự' : null,
      suffixIcon: IconButton(
        tooltip: _visible ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
        onPressed: () => setState(() => _visible = !_visible),
        icon: Icon(
          _visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        ),
      ),
    ),
    validator: _validate,
    onFieldSubmitted: (_) => widget.onSubmitted(),
  );
}

/// Mã 6 số gửi qua email.
class CodeField extends StatelessWidget {
  const CodeField(this.controller, {this.onSubmitted, super.key});

  final TextEditingController controller;

  /// Trống khi phía sau còn ô khác phải nhập.
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.number,
    textInputAction: onSubmitted == null
        ? TextInputAction.next
        : TextInputAction.done,
    onFieldSubmitted: (_) => onSubmitted?.call(),
    autofillHints: const [AutofillHints.oneTimeCode],
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(6),
    ],
    decoration: const InputDecoration(labelText: 'Mã 6 số'),
    validator: (value) => value?.length == 6 ? null : 'Mã gồm 6 chữ số.',
  );
}
