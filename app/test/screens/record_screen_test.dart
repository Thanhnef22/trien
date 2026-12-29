import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/recording/location_source.dart';
import 'package:trien/recording/recording_controller.dart';
import 'package:trien/screens/record_screen.dart';
import 'package:trien/track/track_point.dart';

import '../support/harness.dart';
import '../support/tracks.dart';

const screen = RecordScreen();

void main() {
  /// Đi [seconds] giây, mỗi giây 3 m.
  Future<void> walk(WidgetTester tester, Harness app, int seconds) async {
    for (final point in northLine(count: seconds, stepM: 3.2, stepS: 1)) {
      app.source.emit(point);
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> hold(WidgetTester tester, Harness app, Duration time) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('finish'))),
    );
    await tester.pump();
    await tester.pump(time);
    await gesture.up();
    await app.settle();
  }

  appTest('chọn môn rồi bắt đầu', (tester, app) async {
    await app.open(home: screen);
    await app.tap(find.text('Đạp xe'));
    await app.tap(find.text('Bắt đầu'));
    expect(app.recording.phase, RecordingPhase.recording);
    expect(app.recording.sport, Sport.ride);
    expect(find.text('Đang tìm GPS'), findsOneWidget);
    // Đạp xe đọc tốc độ dễ hơn pace.
    expect(find.text('KM/H'), findsOneWidget);
  });

  appTest('hiện quãng đường, thời gian, pace', (tester, app) async {
    await app.open(home: screen);
    await app.tap(find.text('Bắt đầu'));
    await walk(tester, app, 100);
    expect(find.text('GPS tốt'), findsOneWidget);
    expect(find.text('0,31'), findsOneWidget);
    expect(find.text('1:40'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^5:[12]\d$')), findsOneWidget);
  });

  appTest('từ chối quyền hẳn thì có nút mở cài đặt', (tester, app) async {
    app.source.problem = LocationProblem.deniedForever;
    await app.open(home: screen);
    await app.tap(find.text('Bắt đầu'));
    expect(app.recording.phase, RecordingPhase.idle);
    await app.tap(find.text('Mở cài đặt'));
    expect(app.source.opened, LocationProblem.deniedForever);

    app.source.problem = null;
    await app.tap(find.text('Bắt đầu'));
    expect(app.recording.phase, RecordingPhase.recording);
  });

  appTest(
    'đã đăng nhập thì không nói dữ liệu chỉ nằm trên máy',
    signedInAs: 'an',
    (tester, app) async {
      app.source.problem = LocationProblem.denied;
      await app.open(home: screen);
      await app.tap(find.text('Bắt đầu'));
      expect(find.textContaining('Triền cần quyền vị trí'), findsOneWidget);
      expect(find.textContaining('chỉ nằm trên máy này'), findsNothing);
    },
  );

  appTest('mỗi loại lỗi vị trí có câu riêng', (tester, app) async {
    await app.open(home: screen);
    for (final (problem, text) in [
      (LocationProblem.serviceOff, 'Vị trí của máy đang tắt'),
      (LocationProblem.denied, 'Triền cần quyền vị trí để ghi đường chạy'),
      (LocationProblem.approximateOnly, 'Cần vị trí chính xác'),
    ]) {
      app.source.problem = problem;
      await app.tap(find.text('Bắt đầu'));
      expect(find.textContaining(text), findsOneWidget);
    }
  });

  appTest('tạm dừng rồi tiếp tục', (tester, app) async {
    await app.open(home: screen);
    await app.tap(find.text('Bắt đầu'));
    await app.tap(find.text('Tạm dừng'));
    expect(app.recording.phase, RecordingPhase.paused);
    expect(find.text('Đang tạm dừng'), findsOneWidget);
    await app.tap(find.text('Tiếp tục'));
    expect(app.recording.phase, RecordingPhase.recording);
  });

  appTest('chạm nhanh nút kết thúc không kết thúc, giữ 1 giây thì có', (
    tester,
    app,
  ) async {
    await app.open(home: screen);
    await app.tap(find.text('Bắt đầu'));
    await walk(tester, app, 70);
    await hold(tester, app, const Duration(milliseconds: 400));
    expect(app.recording.phase, RecordingPhase.recording);
    expect(find.text('Giữ 1 giây để kết thúc'), findsOneWidget);

    await hold(tester, app, const Duration(milliseconds: 1100));
    expect(app.recording.phase, RecordingPhase.idle);
    final saved = await app.saved();
    expect(saved.single.distanceM, closeTo(220, 5));
  });

  appTest('trình đọc màn hình kết thúc được, có xác nhận', (tester, app) async {
    await app.open(home: screen);
    await app.tap(find.text('Bắt đầu'));
    await walk(tester, app, 70);
    final node = tester.getSemantics(find.byKey(const Key('finish')));
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await app.settle();
    expect(find.text('Kết thúc buổi tập?'), findsOneWidget);
    expect(app.recording.phase, RecordingPhase.recording);
    await app.tap(find.text('Kết thúc'));
    expect(app.recording.phase, RecordingPhase.idle);
  });

  for (final (answer, count) in [('Lưu', 1), ('Bỏ', 0)]) {
    appTest('buổi 0 điểm hỏi có lưu không: $answer', (tester, app) async {
      await app.open(home: screen);
      await app.tap(find.text('Bắt đầu'));
      await hold(tester, app, const Duration(milliseconds: 1100));
      expect(find.text('Buổi tập rất ngắn'), findsOneWidget);
      expect(app.recording.phase, RecordingPhase.recording);
      await app.tap(find.text(answer));
      expect(app.recording.phase, RecordingPhase.idle);
      expect(await app.saved(), hasLength(count));
    });
  }

  appTest(
    'chữ phóng to 1.3 không tràn ở màn 360x640',
    size: const Size(360, 640),
    (tester, app) async {
      await app.open(home: screen, textScale: 1.3);
      app.source.problem = LocationProblem.deniedForever;
      await app.tap(find.text('Bắt đầu'));
      app.source.problem = null;
      await app.tap(find.text('Bắt đầu'));
      await walk(tester, app, 20);
      await app.tap(find.text('Tạm dừng'));
      expect(tester.takeException(), isNull);
    },
  );
}
