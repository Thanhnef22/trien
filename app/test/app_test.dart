import 'package:flutter/material.dart';
import 'package:trien/app/shell.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

void main() {
  appTest('đổi chế độ tối ngay', (tester, app) async {
    await app.open();
    await app.theme.setMode(ThemeMode.dark);
    await app.settle();
    final context = tester.element(find.byType(Shell));
    expect(Theme.of(context).brightness, Brightness.dark);
  });
}
