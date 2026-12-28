import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/recording/recording_controller.dart';
import 'package:trien/screens/record_screen.dart';
import 'package:trien/track/track_point.dart';

import 'support/activities.dart';
import 'support/harness.dart';
import 'support/tracks.dart';

void main() {
  /// Để lại một buổi dang dở như khi app bị tắt.
  Future<String> leaveOpen(Harness app) async {
    final id = await app.store.start(Sport.run, trackStart);
    for (final point in northLine(count: 40, stepM: 10, stepS: 4)) {
      await app.store.addPoint(id, point);
    }
    return id;
  }

  appTest('bốn tab và nút ghi; Dữ liệu nằm trong Cài đặt', (tester, app) async {
    await app.open();
    expect(find.text('DỮ LIỆU'), findsNothing);
    for (final tab in ['ĐOẠN ĐƯỜNG', 'NHẬT KÝ', 'THÁNG', 'HÔM NAY']) {
      await app.tap(find.text(tab));
    }
    await app.tap(find.byTooltip('Cài đặt'));
    expect(find.text('Chọn tệp GPX'), findsOneWidget);
    await app.tap(find.byTooltip('Quay lại'));
    await app.tap(find.bySemanticsLabel('Ghi buổi tập mới'));
    expect(find.byType(RecordScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  appTest('nút quay lại khi đang ghi không dừng việc ghi', (tester, app) async {
    await app.open();
    await app.tap(find.bySemanticsLabel('Ghi buổi tập mới'));
    await app.tap(find.text('Bắt đầu'));
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(find.byType(RecordScreen), findsNothing);
    expect(app.recording.phase, RecordingPhase.recording);
    expect(app.source.watching, isTrue);

    await tester.pump(const Duration(seconds: 60));
    expect(find.textContaining('1:0'), findsOneWidget);
    await app.tap(find.bySemanticsLabel(RegExp('Đang ghi')));
    expect(find.text('Tạm dừng'), findsOneWidget);
  });

  appTest('mở lại app vào ngày khác thì ngày, tuần và tháng đổi theo', (
    tester,
    app,
  ) async {
    await saveRun(app.store, start: DateTime(2026, 11, 29, 8), name: 'Sáng');
    await app.open();
    expect(find.text('CHỦ NHẬT, 29/11'), findsOneWidget);
    await app.tap(find.text('NHẬT KÝ'));
    expect(find.text('25:00'), findsWidgets);
    await app.tap(find.text('THÁNG'));
    expect(find.text('Tháng 11'), findsOneWidget);

    for (final state in <AppLifecycleState>[.inactive, .hidden, .paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(hours: 48));
    for (final state in <AppLifecycleState>[.hidden, .inactive, .resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await app.settle();
    expect(find.text('Tháng 12'), findsOneWidget);
    await app.tap(find.text('NHẬT KÝ'));
    expect(find.text('0:00'), findsOneWidget);
    await app.tap(find.text('HÔM NAY'));
    expect(find.text('THỨ BA, 1/12'), findsOneWidget);
  });

  appTest('mở app có buổi dang dở: tiếp tục', (tester, app) async {
    await leaveOpen(app);
    await app.open();
    expect(find.text('Còn buổi tập chưa kết thúc'), findsOneWidget);
    expect(find.textContaining('0,4 km'), findsOneWidget);
    await app.tap(find.text('Tiếp tục'));
    expect(app.recording.phase, RecordingPhase.recording);
    expect(find.byType(RecordScreen), findsOneWidget);
  });

  appTest('mở app có buổi dang dở: kết thúc và lưu', (tester, app) async {
    final id = await leaveOpen(app);
    await app.open();
    await app.tap(find.text('Kết thúc và lưu'));
    expect(app.recording.phase, RecordingPhase.idle);
    expect((await app.saved()).single.id, id);
  });

  appTest('mở app có buổi dang dở: xóa phải xác nhận', (tester, app) async {
    await leaveOpen(app);
    await app.open();
    await app.tap(find.text('Xóa'));
    await app.tap(find.text('Giữ lại'));
    expect(find.text('Còn buổi tập chưa kết thúc'), findsOneWidget);
    await app.tap(find.text('Xóa'));
    await app.tap(find.text('Xóa buổi tập'));
    expect(app.recording.phase, RecordingPhase.idle);
    expect(await app.store.recoverOpen(), isNull);
  });

  appTest('không tràn ở màn nhỏ, chữ to', size: const Size(360, 640), (
    tester,
    app,
  ) async {
    await leaveOpen(app);
    await app.open(textScale: 1.3);
    expect(tester.takeException(), isNull);
  });
}
