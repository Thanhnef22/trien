import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../account/account_controller.dart';
import '../account/workspace.dart';
import '../data/activity_store.dart';
import '../recording/recording_controller.dart';
import 'options.dart';
import 'theme_controller.dart';

/// Dựng lại cả app khi đổi tài khoản, vì mọi màn hình đang đọc database cũ.
class AppRoot extends StatelessWidget {
  const AppRoot({
    required this.account,
    required this.theme,
    required this.options,
    required this.child,
    this.now = DateTime.now,
    this.mapTiles = NetworkTileProvider.new,
    super.key,
  });

  final AccountController account;
  final ThemeController theme;
  final Options options;
  final DateTime Function() now;
  final TileProvider Function() mapTiles;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: account,
    builder: (context, _) => AppScope._(
      key: ObjectKey(account.workspace),
      account: account,
      workspace: account.workspace,
      theme: theme,
      options: options,
      now: now,
      mapTiles: mapTiles,
      child: child,
    ),
  );
}

/// Những thứ mọi màn hình đều lấy từ đây.
class AppScope extends InheritedWidget {
  const AppScope._({
    required this.account,
    required this.workspace,
    required this.theme,
    required this.options,
    required this.now,
    required this.mapTiles,
    required super.child,
    super.key,
  });

  final AccountController account;
  final Workspace workspace;
  final ThemeController theme;
  final Options options;
  final DateTime Function() now;
  final TileProvider Function() mapTiles;

  ActivityStore get store => workspace.store;
  RecordingController get recording => workspace.recording;

  static AppScope of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) => false;
}
