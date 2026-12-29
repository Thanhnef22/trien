import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/options.dart';
import '../app/theme.dart';

/// Một dòng bật tắt trong Cài đặt.
class OptionSwitch extends StatelessWidget {
  const OptionSwitch(this.option, {required this.label, super.key});

  final Option option;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final options = AppScope.of(context).options;
    return ListenableBuilder(
      listenable: options,
      builder: (context, _) => SwitchListTile(
        value: options[option],
        onChanged: (on) => options.set(option, on: on),
        contentPadding: EdgeInsets.zero,
        activeThumbColor: colors.canvas,
        activeTrackColor: colors.ink,
        title: Text(label, style: TrienText.body.copyWith(color: colors.ink)),
      ),
    );
  }
}
