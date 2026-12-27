import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/recording/recording_controller.dart';
import 'package:trien/screens/record_screen.dart';
import 'package:trien/track/track_point.dart';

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

  appTest('bốn tab và nút ghi', (tester, app) async {
    await app.open();
    for (final tab in ['HÔM NAY', 'NHẬT KÝ', 'THÁNG', 'DỮ LIỆU']) {
      await app.tap(find.text(tab));
    }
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
