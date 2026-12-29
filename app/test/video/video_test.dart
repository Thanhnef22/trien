import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/screens/video_screen.dart';
import 'package:trien/track/privacy.dart';
import 'package:trien/track/track_point.dart';
import 'package:trien/track/track_summary.dart';
import 'package:trien/video/story.dart';

import '../support/activities.dart';
import '../support/harness.dart';
import '../support/tracks.dart';

void main() {
  test('đường trong video không có điểm nào trong 200 m quanh hai đầu', () {
    // Từ nhà đi bắc 1 km, quay về ngang qua nhà, đi nam 1 km.
    final points = [
      ...northLine(count: 101, stepM: 10, stepS: 4),
      ...northLine(count: 200, stepM: -10, stepS: 4, fromM: 990, fromS: 404),
    ];
    final whole = TrackSummary.of(points, Sport.run);
    final open = openTrack(points, whole);
    expect(open.kept, isNotEmpty);
    expect(open.altitudes, hasLength(open.kept.length));
    for (final kept in open.kept) {
      for (final home in [points.first, points.last]) {
        expect(distanceBetween(home, kept.point), greaterThan(200));
      }
    }
    // Hai bên nhà không được nối thẳng qua nhà.
    expect({for (final kept in open.kept) kept.part}, {0, 1});
    expect(open.distanceM, whole.distanceM);
  });

  appTest('tạo video rồi mở bảng chia sẻ', (tester, app) async {
    final id = await recordRun(app.store);
    final activity = (await app.store.find(id))!;
    final shared = <String>[];
    Story? written;
    await app.open(
      home: VideoScreen(
        activity: activity,
        write: (story, {required onProgress, required cancelled}) async {
          written = story;
          onProgress(0.42);
          await Future<void>.delayed(const Duration(seconds: 1));
          return 'video.mp4';
        },
        share: (path) async => shared.add(path),
      ),
    );
    await tester.tap(find.text('Tạo và chia sẻ'));
    await tester.pump();
    expect(find.text('Đang tạo 42%'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(shared, ['video.mp4']);
    expect(find.text('Tạo và chia sẻ'), findsOneWidget);
    final first = written!.track.kept.first.point;
    expect(
      distanceBetween(first, northLine(count: 1, stepM: 0, stepS: 1).single),
      greaterThan(200),
    );
  });

  appTest('lỗi thì báo và cho thử lại', (tester, app) async {
    final id = await recordRun(app.store);
    await app.open(
      home: VideoScreen(
        activity: (await app.store.find(id))!,
        write: (_, {required onProgress, required cancelled}) async =>
            throw StateError('hỏng'),
      ),
    );
    await app.tap(find.text('Tạo và chia sẻ'));
    expect(find.text('Chưa tạo được video. Bạn thử lại nhé.'), findsOneWidget);
    expect(find.text('Tạo và chia sẻ'), findsOneWidget);
  });

  appTest('buổi quá ngắn thì nói rõ, không có nút tạo', (tester, app) async {
    final id = await recordRun(app.store, km: 0.35);
    await app.open(
      home: VideoScreen(activity: (await app.store.find(id))!),
      textScale: 1.3,
    );
    expect(find.textContaining('Buổi này quá ngắn'), findsOneWidget);
    expect(find.text('Tạo và chia sẻ'), findsNothing);
  });

  appTest('không tràn ở màn nhỏ, chữ to', (tester, app) async {
    final id = await recordRun(app.store);
    await app.open(
      home: VideoScreen(activity: (await app.store.find(id))!),
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
  }, size: const Size(320, 568));
}
