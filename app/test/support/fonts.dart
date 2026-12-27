import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Test mặc định vẽ chữ thành ô vuông; ảnh chuẩn cần phông thật.
Future<void> loadFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final files = manifest.listAssets().where((path) => path.endsWith('.ttf'));
  const families = ['BarlowCondensed', 'Inter', 'JetBrainsMono'];
  for (final family in families) {
    final loader = FontLoader(family);
    files
        .where((path) => path.split('/').last.startsWith(family))
        .forEach((path) => loader.addFont(rootBundle.load(path)));
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}
