import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/track_cases.dart';

void main() {
  test('dữ liệu chung khớp với bộ lọc hiện tại', () {
    final file = File('../shared/track_cases.json').readAsStringSync();
    expect(
      trackCasesJson() == file.replaceAll('\r\n', '\n'),
      isTrue,
      reason: 'Chạy `dart run tool/track_cases.dart` rồi commit tệp mới',
    );
  });
}
