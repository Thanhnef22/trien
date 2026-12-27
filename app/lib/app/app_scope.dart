import 'package:flutter/widgets.dart';

import '../data/activity_store.dart';
import '../recording/recording_controller.dart';
import 'theme_controller.dart';

/// Những thứ sống suốt đời app, mọi màn hình đều lấy từ đây.
class AppScope extends InheritedWidget {
  const AppScope({
    required this.store,
    required this.recording,
    required this.theme,
    required super.child,
    this.now = DateTime.now,
    super.key,
  });

  final ActivityStore store;
  final RecordingController recording;
  final ThemeController theme;
  final DateTime Function() now;

  static AppScope of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) => false;
}
