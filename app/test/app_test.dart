import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trien/app/theme_controller.dart';
import 'package:trien/main.dart';

void main() {
  testWidgets('app mở được và đổi chế độ tối ngay', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeController(await SharedPreferences.getInstance());
    await tester.pumpWidget(TrienApp(themeController: controller));
    expect(find.text('Chưa có buổi tập nào'), findsOneWidget);

    await controller.setMode(ThemeMode.dark);
    await tester.pumpAndSettle();

    final context = tester.element(find.text('Chưa có buổi tập nào'));
    expect(Theme.of(context).brightness, Brightness.dark);
  });
}
