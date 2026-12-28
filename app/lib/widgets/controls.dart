import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Nút chính của màn hình.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    super.key,
  });

  final String label;
  final IconData? icon;

  /// Trống thì nút mờ đi.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: icon == null ? null : Icon(icon, size: 22),
      label: Text(label, textAlign: TextAlign.center),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(TrienSpace.ctaHeight),
        textStyle: TrienText.rowTitle,
        shape: const StadiumBorder(),
      ),
    );
  }
}

/// Nút phụ, cùng cỡ với [PrimaryButton].
class QuietButton extends StatelessWidget {
  const QuietButton({
    required this.label,
    required this.onPressed,
    this.danger = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size.fromHeight(TrienSpace.ctaHeight),
        textStyle: TrienText.rowTitle,
        foregroundColor: danger
            ? Theme.of(context).colorScheme.error
            : colors.ink,
        shape: const StadiumBorder(),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

class RoundButton extends StatelessWidget {
  const RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        backgroundColor: colors.surface,
        foregroundColor: colors.ink,
        disabledBackgroundColor: colors.surface.withValues(alpha: 0.5),
      ),
    );
  }
}

/// Thẻ trắng có bóng xanh.
class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.padding = const EdgeInsets.all(TrienSpace.cardPadding),
    this.radius = TrienRadius.card,
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final corners = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: colors.shadowTint.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        borderRadius: corners,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Trả `true` nếu chọn [yes], `false` nếu chọn [no], trống nếu đóng hộp.
Future<bool?> ask(
  BuildContext context, {
  required String title,
  required String message,
  required String yes,
  required String no,
  bool danger = false,
}) => showDialog<bool>(
  context: context,
  builder: (context) {
    final colors = TrienColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surface,
      scrollable: true,
      title: Text(
        title,
        style: TrienText.outingName.copyWith(color: colors.ink),
      ),
      content: Text(
        message,
        style: TrienText.caption.copyWith(
          color: colors.secondary,
          fontSize: 14,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(no),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: danger
              ? TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                )
              : null,
          child: Text(yes),
        ),
      ],
    );
  },
);

/// Bỏ khoảng trắng thừa trong tên người dùng gõ.
String oneLine(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Hỏi một dòng chữ; trống nếu bấm Hủy.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  required String yes,
  String? message,
  String initial = '',
  int? maxLength,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextDialog(
    title: title,
    label: label,
    yes: yes,
    message: message,
    initial: initial,
    maxLength: maxLength,
  ),
);

/// Hỏi mật khẩu trước khi làm việc không lấy lại được.
Future<String?> askPassword(
  BuildContext context, {
  required String title,
  required String message,
  required String yes,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextDialog(
    title: title,
    label: 'Mật khẩu',
    yes: yes,
    message: message,
    password: true,
  ),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.yes,
    this.message,
    this.initial = '',
    this.maxLength,
    this.password = false,
  });

  final String title;
  final String label;
  final String yes;
  final String? message;
  final String initial;
  final int? maxLength;
  final bool password;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  String get _value => widget.password ? _text.text : oneLine(_text.text);

  void _save() {
    if (_value.isNotEmpty) Navigator.pop(context, _value);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surface,
      scrollable: true,
      title: Text(widget.title, style: TrienText.outingName),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.message case final message?) ...[
            Text(
              message,
              style: TrienText.caption.copyWith(
                color: colors.secondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _text,
            autofocus: true,
            obscureText: widget.password,
            maxLength: widget.maxLength,
            textCapitalization: widget.password
                ? TextCapitalization.none
                : TextCapitalization.sentences,
            decoration: InputDecoration(labelText: widget.label),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        ListenableBuilder(
          listenable: _text,
          builder: (context, _) => TextButton(
            onPressed: _value.isEmpty ? null : _save,
            style: widget.password
                ? TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  )
                : null,
            child: Text(widget.yes),
          ),
        ),
      ],
    );
  }
}

void tell(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );
