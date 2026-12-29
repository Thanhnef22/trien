import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trien/account/account_controller.dart';
import 'package:trien/app/theme_controller.dart';
import 'package:trien/screens/settings_screen.dart';
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';

import '../support/fake_api.dart';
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
      home: Scaffold(body: SettingsScreen(pick: () async => file)),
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
    await app.open(home: const Scaffold(body: SettingsScreen()));
    await tester.scrollUntilVisible(find.text('Tối'), 200);
    await tester.ensureVisible(find.text('Tối'));
    await app.settle();
    await app.tap(find.text('Tối'));
    expect(app.theme.mode, ThemeMode.dark);
    final again = ThemeController(await SharedPreferences.getInstance());
    expect(again.mode, ThemeMode.dark);
  });

  appTest('không tràn ở màn nhỏ, chữ to', size: const Size(360, 640), (
    tester,
    app,
  ) async {
    await app.open(
      home: const Scaffold(body: SettingsScreen()),
      textScale: 1.3,
    );
    await tester.scrollUntilVisible(find.text('Giấy phép mã nguồn mở'), 200);
    expect(tester.takeException(), isNull);
  });

  appTest('Hôm nay có nút Cài đặt mở nhập GPX, sáng tối, tài khoản', (
    tester,
    app,
  ) async {
    await app.open();
    await app.tap(find.byTooltip('Cài đặt'));
    for (final title in ['Tài khoản', 'Nhập buổi tập', 'Giao diện']) {
      await tester.scrollUntilVisible(find.text(title), 200);
    }
    await tester.scrollUntilVisible(
      find.textContaining('chỉ nằm trên máy này'),
      200,
    );
    await tester.fling(find.byType(ListView).last, const Offset(0, 2000), 5000);
    await app.settle();
    await app.tap(find.byTooltip('Quay lại'));
    expect(find.byTooltip('Cài đặt'), findsOneWidget);
  });

  appTest('bản không có máy chủ không hiện phần tài khoản', hasServer: false, (
    tester,
    app,
  ) async {
    await app.open(home: const Scaffold(body: SettingsScreen()));
    expect(find.text('Tài khoản'), findsNothing);
    expect(find.text('Nhập buổi tập'), findsOneWidget);
  });

  appTest('đã đăng nhập: tên, email, đổi tên', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await app.open(home: const Scaffold(body: SettingsScreen()));
    expect(find.text('Nguyễn An'), findsOneWidget);
    expect(find.text('an@example.com'), findsOneWidget);
    expect(find.textContaining('chỉ nằm trên máy này'), findsNothing);
    await app.tap(find.text('Đổi tên hiển thị'));
    await tester.enterText(find.byType(TextField), ' Gió  Đê ');
    await tester.pump();
    await app.tap(find.text('Lưu tên'));
    expect(find.text('Gió Đê'), findsOneWidget);
    expect(app.server.names['an'], 'Gió Đê');
  });

  appTest(
    'đăng xuất khi còn buổi chưa tải lên thì báo trước',
    signedInAs: 'an',
    (tester, app) async {
      app.server.offline = true;
      await app.store.import(readGpx(utf8.encode(valid)), Sport.run);
      await app.open(home: const Scaffold(body: SettingsScreen()));
      await tapText(tester, app, 'Đăng xuất');
      expect(
        find.text(
          'Còn 1 buổi chưa tải lên. Chúng được giữ trên máy này và sẽ gửi khi '
          'bạn đăng nhập lại.',
        ),
        findsOneWidget,
      );
      await app.tap(find.widgetWithText(TextButton, 'Ở lại'));
      expect(app.account.state, AccountState.signedIn);
      await tapText(tester, app, 'Đăng xuất');
      await app.tap(find.widgetWithText(TextButton, 'Đăng xuất').last);
      expect(app.account.state, AccountState.guest);
    },
  );

  appTest('trạng thái đồng bộ và nút đồng bộ ngay', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await app.open(home: const Scaffold(body: SettingsScreen()));
    expect(find.text('Đã đồng bộ'), findsOneWidget);
    app.server.offline = true;
    await app.tap(find.text('Đồng bộ ngay'));
    expect(find.textContaining('Chưa có mạng'), findsOneWidget);
    app.server
      ..offline = false
      ..before = (_) async => FakeApi.error(500, 'internal_error');
    await app.tap(find.text('Đồng bộ ngay'));
    expect(find.textContaining('Máy chủ đang gặp sự cố'), findsOneWidget);
    app.server.before = null;
    await app.tap(find.text('Đồng bộ ngay'));
    expect(find.text('Đã đồng bộ'), findsOneWidget);
  });

  appTest('hộp xóa tài khoản nói đoạn đường còn lại', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await app.open(home: const Scaffold(body: SettingsScreen()));
    await tapText(tester, app, 'Xóa tài khoản');
    expect(
      find.text(
        'Mọi buổi tập và thành tích của bạn sẽ bị xóa hẳn. Đoạn đường bạn đã '
        'tạo vẫn còn, nhưng không còn tên bạn.',
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'sai');
    await tester.pump();
    await app.tap(find.text('Xóa hẳn'));
    expect(find.text('Mật khẩu không đúng.'), findsOneWidget);
    expect(app.account.state, AccountState.signedIn);

    await tapText(tester, app, 'Xóa tài khoản');
    await tester.enterText(find.byType(TextField), password);
    await tester.pump();
    await app.tap(find.text('Xóa hẳn'));
    expect(app.account.state, AccountState.guest);
  });

  appTest(
    'tài khoản không tràn ở màn nhỏ, chữ to',
    signedInAs: 'an',
    size: const Size(360, 640),
    (tester, app) async {
      await app.open(
        home: const Scaffold(body: SettingsScreen()),
        textScale: 1.3,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await app.settle();
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> tapText(WidgetTester tester, Harness app, String text) async {
  await tester.ensureVisible(find.text(text));
  await app.settle();
  await app.tap(find.text(text));
}
