import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account/account_controller.dart';
import 'account/api_client.dart';
import 'account/workspace.dart';
import 'app/app_scope.dart';
import 'app/options.dart';
import 'app/shell.dart';
import 'app/theme.dart';
import 'app/theme_controller.dart';
import 'recording/location_source.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in const ['BarlowCondensed', 'Inter', 'JetBrainsMono']) {
      final license = await rootBundle.loadString('assets/fonts/OFL-$font.txt');
      yield LicenseEntryWithLineBreaks([font], license);
    }
  });
  final preferences = await SharedPreferences.getInstance();
  final url = configuredApiUrl();
  final api = url == null ? null : ApiClient(url);
  final options = Options(preferences);
  final account = AccountController(
    preferences,
    api,
    open: (user) => Workspace.open(
      user: user,
      api: api,
      source: const GeolocatorSource(),
      options: options,
    ),
  );
  await account.restore();
  runApp(
    AppRoot(
      account: account,
      theme: ThemeController(preferences),
      options: options,
      child: const TrienApp(),
    ),
  );
}

class TrienApp extends StatelessWidget {
  const TrienApp({this.home, super.key});

  /// Thay cho màn hình chính, dùng khi test một màn hình.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    return ListenableBuilder(
      listenable: theme,
      builder: (context, _) => MaterialApp(
        title: 'Triền',
        debugShowCheckedModeBanner: false,
        theme: TrienTheme.light,
        darkTheme: TrienTheme.dark,
        themeMode: theme.mode,
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home ?? const Shell(),
      ),
    );
  }
}
