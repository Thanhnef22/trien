import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'story.dart';

/// Người dùng đóng màn hình giữa chừng.
class VideoCancelled implements Exception {
  const VideoCancelled();
}

const _channel = MethodChannel('trien/video');
const _scale = 2;
const _fps = 24;
const videoSeconds = 8;

/// Dựng từng khung rồi để Android nén thành MP4. Trả về đường dẫn tệp tạm; lần
/// tạo sau ghi đè lên tệp này.
Future<String> writeVideo(
  Story story, {
  required void Function(double done) onProgress,
  required bool Function() cancelled,
}) async {
  final path = p.join((await getTemporaryDirectory()).path, 'trien.mp4');
  final width = Story.size.width.toInt() * _scale;
  final height = Story.size.height.toInt() * _scale;
  const frames = _fps * videoSeconds;
  try {
    await _channel.invokeMethod<void>('start', {
      'path': path,
      'width': width,
      'height': height,
      'fps': _fps,
    });
    for (var i = 0; i < frames; i++) {
      if (cancelled()) throw const VideoCancelled();
      final recorder = ui.PictureRecorder();
      story.paint(ui.Canvas(recorder)..scale(_scale.toDouble()), i / frames);
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, height);
      picture.dispose();
      final bytes = await image.toByteData();
      image.dispose();
      await _channel.invokeMethod<void>('frame', bytes!.buffer.asUint8List());
      onProgress((i + 1) / frames);
    }
    await _channel.invokeMethod<void>('finish');
    return path;
  } on Object {
    await _channel.invokeMethod<void>('cancel').catchError((_) {});
    rethrow;
  }
}
