import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trien/app/theme.dart';
import 'package:trien/app/theme_controller.dart';

double contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return (max(first, second) + 0.05) / (min(first, second) + 0.05);
}

void main() {
  test('chữ chính đủ tương phản ở cả hai chế độ', () {
    for (final theme in [TrienTheme.light, TrienTheme.dark]) {
      final colors = theme.extension<TrienColors>()!;
      expect(contrast(colors.ink, colors.canvas), greaterThanOrEqualTo(4.5));
      expect(
        contrast(colors.secondary, colors.surface),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  test('chế độ sáng tối được nhớ lại', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final controller = ThemeController(preferences);
    expect(controller.mode, ThemeMode.system);
    var notified = 0;
    controller.addListener(() => notified++);

    await controller.setMode(ThemeMode.dark);

    expect(notified, 1);
    expect(ThemeController(preferences).mode, ThemeMode.dark);
  });

  test('giá trị lạ đã lưu thì theo hệ thống', () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'neon'});
    final preferences = await SharedPreferences.getInstance();
    expect(ThemeController(preferences).mode, ThemeMode.system);
  });
}
