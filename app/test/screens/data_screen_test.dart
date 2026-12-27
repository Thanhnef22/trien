import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trien/app/theme_controller.dart';
import 'package:trien/screens/data_screen.dart';
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';

import '../support/harness.dart';
import '../support/tracks.dart';

class HugeFile extends XFile {
  HugeFile() : super('huge.gpx');

  @override
  Future<int> length() async => maxGpxBytes + 1;

  @override
  Future<Uint8List> readAsBytes() => throw StateError('không được đọc');
}

XFile gpx(String text) => XFile.fromData(utf8.encode(text));

void main() {
  final valid = writeGpx(
    name: 'Dốc cầu',
    sport: Sport.run,
    points: northLine(count: 100, stepM: 10, stepS: 3),
  );

  Future<void> pick(Harness app, XFile? file) async {
    await app.open(
      home: Scaffold(body: DataScreen(pick: () async => file)),
    );
    await app.tap(find.text('Chọn tệp GPX'));
  }

  appTest('nhập GPX thành công rồi mở chi tiết', (tester, app) async {
    await pick(app, gpx(valid));
    await app.waitFor(find.byType(DetailScreen));
    final saved = (await app.saved()).single;
    expect(saved.name, 'Dốc cầu');
    expect(saved.imported, isTrue);
  });

  appTest('nhập trùng thì báo, không thêm', (tester, app) async {
    await app.store.import(readGpx(utf8.encode(valid)), Sport.run);
    await pick(app, gpx(valid));
    await app.waitFor(find.textContaining('đã có trong Nhật ký'));
    expect(find.textContaining('đã có trong Nhật ký'), findsOneWidget);
    expect(await app.saved(), hasLength(1));
  });

  const head = '<gpx version="1.1"><trk><trkseg>';
  const tail = '</trkseg></trk></gpx>';
  for (final (name, file, text) in [
    ('quá lớn', HugeFile(), 'lớn hơn 20 MB'),
    ('hỏng', gpx('không phải xml'), 'không phải GPX'),
    ('không có đường chạy', gpx('<gpx version="1.1"></gpx>'), 'không có đường'),
    (
      'không có thời gian',
      gpx('$head<trkpt lat="21" lon="105"/><trkpt lat="21.1" lon="105"/>$tail'),
      'không ghi thời gian',
    ),
  ]) {
    appTest('tệp $name có câu riêng', (tester, app) async {
      await pick(app, file);
      await app.waitFor(find.textContaining(text));
      expect(find.textContaining(text), findsOneWidget);
      expect(await app.saved(), isEmpty);
    });
  }

  appTest('tệp không ghi môn thì hỏi môn', (tester, app) async {
    final unknown = valid.replaceAll(RegExp('<type>.*?</type>'), '');
    await pick(app, gpx(unknown));
    await app.waitFor(find.text('Buổi này là môn gì?'));
    await app.tap(find.text('Leo núi'));
    await app.waitFor(find.byType(DetailScreen));
    expect((await app.saved()).single.sport, Sport.hike);
  });

  appTest('không chọn tệp thì không làm gì', (tester, app) async {
    await pick(app, null);
    expect(find.byType(SnackBar), findsNothing);
    expect(await app.saved(), isEmpty);
  });

  appTest('đổi sáng tối được nhớ lại', (tester, app) async {
    await app.open(home: const Scaffold(body: DataScreen()));
    await app.tap(find.text('Tối'));
    expect(app.theme.mode, ThemeMode.dark);
    final again = ThemeController(await SharedPreferences.getInstance());
    expect(again.mode, ThemeMode.dark);
  });

  appTest('không tràn ở màn nhỏ, chữ to', size: const Size(360, 640), (
    tester,
    app,
  ) async {
    await app.open(home: const Scaffold(body: DataScreen()), textScale: 1.3);
    expect(tester.takeException(), isNull);
  });
}
