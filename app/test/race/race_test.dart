import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/app/options.dart';
import 'package:trien/race/coach.dart';
import 'package:trien/screens/record_screen.dart';
import 'package:trien/screens/settings_screen.dart';
import 'package:trien/track/track_point.dart';

import '../support/activities.dart';
import '../support/fake_api.dart';
import '../support/harness.dart';
import '../support/tracks.dart';

/// An từng chạy thẳng về bắc 10 m mỗi 3 giây, có kỷ lục 3:00 trên đoạn từ mét
/// 500 tới mét 1100.
Future<void> withRecord(Harness app) async {
  final id = await recordRun(app.store);
  final segment = FakeApi.segment(startLat: 21 + 500 / 111194.9266);
  app.server.records = [
    {
      for (final key in ['id', 'name', 'sport', 'lengthM', 'points'])
        key: segment[key],
      'activityId': id,
      'startedAt': trackStart
          .add(const Duration(seconds: 150))
          .toIso8601String(),
      'finishedAt': trackStart
          .add(const Duration(seconds: 330))
          .toIso8601String(),
      'elapsedS': 180,
    },
  ];
  await app.account.workspace.sync!.sync();
  await app.settle();
}

/// Mỗi giây một điểm, đi [stepM] mét.
Future<void> run(
  Harness app, {
  required double fromM,
  required double toM,
  required double stepM,
}) async {
  final count = (toM - fromM) ~/ stepM;
  for (final point in startingAt(
    app.now(),
    northLine(count: count, stepM: stepM, stepS: 1, fromM: fromM),
  )) {
    app.source.emit(point);
    await app.tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  appTest('mất mạng vẫn đua với kỷ lục, đọc lúc vào, giữa và cuối đoạn', (
    tester,
    app,
  ) async {
    await withRecord(app);
    app.server.offline = true;
    await app.open(home: const RecordScreen());
    await app.tap(find.text('Bắt đầu'));

    await run(app, fromM: 0, toM: 400, stepM: 4);
    expect(find.textContaining('kỷ lục'), findsNothing);
    expect(app.voice.said, isEmpty);

    await run(app, fromM: 400, toM: 1000, stepM: 4);
    expect(find.text('Dốc cầu'), findsOneWidget);
    expect(find.text('Nhanh hơn kỷ lục 3:00'), findsOneWidget);

    await run(app, fromM: 1000, toM: 1200, stepM: 4);
    expect(find.text('Về đích 2:30, tạm tính'), findsOneWidget);
    expect(app.voice.said, [
      'Bắt đầu đua Dốc cầu. Kỷ lục 3 phút.',
      'Nửa đoạn. Nhanh hơn kỷ lục 15 giây.',
      'Về đích. 2 phút 30 giây. Nhanh hơn kỷ lục 30 giây.',
    ]);

    // Kết quả tự ẩn, và km ngoài đoạn lại được đọc.
    await run(app, fromM: 1200, toM: 2020, stepM: 4);
    expect(find.textContaining('Về đích'), findsNothing);
    expect(
      app.voice.said.last,
      '2 ki lô mét. Ki lô mét vừa rồi 4 phút 10 giây.',
    );
  }, signedInAs: 'an');

  appTest(
    'bảng đua không tràn ở màn nhỏ, chữ to',
    (tester, app) async {
      await withRecord(app);
      await app.open(home: const RecordScreen(), textScale: 2);
      await app.recording.start(Sport.run);
      await run(app, fromM: 400, toM: 800, stepM: 2);
      expect(app.recording.race?.behind, greaterThan(Duration.zero));
      expect(find.text('Chậm hơn kỷ lục 3:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.recording.discard();
    },
    signedInAs: 'an',
    size: const Size(320, 568),
  );

  appTest('tắt đua thì không đua, tắt đọc thì chỉ hiện chữ', (
    tester,
    app,
  ) async {
    await withRecord(app);
    await app.options.set(Option.raceVoice, on: false);
    await app.recording.start(Sport.run);
    await run(app, fromM: 400, toM: 800, stepM: 4);
    expect(app.recording.race?.name, 'Dốc cầu');
    expect(app.voice.said, isEmpty);
    await app.recording.discard();
    expect(app.recording.race, isNull);

    await app.options.set(Option.race, on: false);
    await app.recording.start(Sport.run);
    await run(app, fromM: 400, toM: 800, stepM: 4);
    expect(app.recording.race, isNull);
    await app.recording.discard();
  }, signedInAs: 'an');

  appTest('kỷ lục không còn trên máy chủ thì thôi đua', (tester, app) async {
    await withRecord(app);
    final races = app.account.workspace.races!;
    expect(await races.load(Sport.run), hasLength(1));
    expect(await races.load(Sport.ride), isEmpty);
    app.server.records = [];
    await races.refresh();
    expect(await races.load(Sport.run), isEmpty);
  }, signedInAs: 'an');

  appTest('khách chỉ thấy lựa chọn đọc mỗi km', (tester, app) async {
    await app.open(home: const SettingsScreen());
    await tester.scrollUntilVisible(find.text('Đọc mỗi km'), 200);
    expect(find.text('Đua với kỷ lục của mình'), findsNothing);
    await app.tap(find.text('Đọc mỗi km'));
    expect(app.options[Option.kmVoice], isFalse);
  });

  test('đọc thời gian tự nhiên', () {
    expect(spokenDuration(const Duration(seconds: 8)), '8 giây');
    expect(spokenDuration(const Duration(minutes: 5)), '5 phút');
    expect(
      spokenDuration(const Duration(hours: 1, minutes: 2, seconds: 5)),
      '1 giờ 2 phút 5 giây',
    );
  });
}
