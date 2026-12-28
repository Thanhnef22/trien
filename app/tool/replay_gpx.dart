import 'dart:io';

import 'package:trien/track/gpx.dart';

/// Phát một tệp GPX vào GPS của máy ảo Android đang chạy:
/// `dart run tool/replay_gpx.dart <tệp.gpx> [tốc độ]`
Future<void> main(List<String> arguments) async {
  final speed = arguments.length > 1 ? double.tryParse(arguments[1]) : 1.0;
  if (arguments.isEmpty || speed == null || speed <= 0) {
    stderr.writeln(
      'Cách dùng: dart run tool/replay_gpx.dart <tệp.gpx> [tốc độ]',
    );
    exitCode = 64;
    return;
  }
  final points = readGpx(File(arguments[0]).readAsBytesSync()).points;
  final clock = Stopwatch()..start();
  var next = Duration.zero;
  for (final point in points) {
    final due = point.time.difference(points.first.time) * (1 / speed);
    // Máy ảo chỉ báo vị trí mỗi giây một lần.
    if (due < next) continue;
    next = due + const Duration(seconds: 1);
    if (due > clock.elapsed) {
      await Future<void>.delayed(due - clock.elapsed);
    }
    final result = await Process.run('adb', [
      'emu',
      'geo',
      'fix',
      '${point.lng}',
      '${point.lat}',
      '${point.altitude ?? 0}',
    ]);
    if (result.exitCode != 0) {
      stderr.writeln('adb lỗi: ${result.stderr}');
      exitCode = 1;
      return;
    }
  }
  stdout.writeln('Đã phát ${points.length} điểm.');
}
