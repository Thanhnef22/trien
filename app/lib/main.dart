import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/theme.dart';
import 'app/theme_controller.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in const ['BarlowCondensed', 'Inter', 'JetBrainsMono']) {
      final license = await rootBundle.loadString('assets/fonts/OFL-$font.txt');
      yield LicenseEntryWithLineBreaks([font], license);
    }
  });
  final preferences = await SharedPreferences.getInstance();
  runApp(TrienApp(themeController: ThemeController(preferences)));
}

class TrienApp extends StatelessWidget {
  const TrienApp({required this.themeController, super.key});

  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp(
        title: 'Triền',
        debugShowCheckedModeBanner: false,
        theme: TrienTheme.light,
        darkTheme: TrienTheme.dark,
        themeMode: themeController.mode,
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Center(
            child: Text(
              'Chưa có buổi tập nào',
              style: TrienText.outingName,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
