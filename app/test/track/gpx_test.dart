import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';

import '../support/tracks.dart';

Uint8List bytes(String text) => utf8.encode(text);

String gpx(String body, {String version = '1.1'}) =>
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<gpx version="$version" xmlns="http://www.topografix.com/GPX/1/1">'
    '$body</gpx>';

String point(
  int second, {
  String lat = '21.5',
  String lng = '105.8',
  String ele = '<ele>12.5</ele>',
}) =>
    '<trkpt lat="$lat" lon="$lng">$ele'
    '<time>2026-11-29T02:00:${'$second'.padLeft(2, '0')}Z</time></trkpt>';

Matcher throwsProblem(GpxProblem problem) => throwsA(
  isA<GpxException>().having((error) => error.problem, 'problem', problem),
);

void main() {
  test('ghi rồi đọc lại giữ nguyên dữ liệu', () {
    final points = [
      ...northLine(count: 3, stepM: 10, stepS: 4, altitude: (i) => 12.5 + i),
      ...northLine(count: 2, stepM: 10, stepS: 4, leg: 1, fromS: 100),
    ];
    final track = readGpx(
      bytes(
        writeGpx(name: 'Dốc <Bà> & Triền', sport: Sport.hike, points: points),
      ),
    );

    expect(track.name, 'Dốc <Bà> & Triền');
    expect(track.sport, Sport.hike);
    expect(track.points, hasLength(5));
    for (var i = 0; i < points.length; i++) {
      expect(track.points[i].lat, closeTo(points[i].lat, 1e-7));
      expect(track.points[i].lng, closeTo(points[i].lng, 1e-7));
      expect(track.points[i].altitude, points[i].altitude);
      expect(track.points[i].time, points[i].time);
      expect(track.points[i].leg, points[i].leg);
      expect(track.points[i].accuracy, 0);
    }
  });

  test('đọc GPX 1.0 và 1.1', () {
    for (final version in ['1.0', '1.1']) {
      final file = gpx(
        '<trk><name>Sáng</name><trkseg>${point(1)}${point(2)}</trkseg></trk>',
        version: version,
      );
      final track = readGpx(bytes(file));
      expect(track.name, 'Sáng');
      expect(track.sport, isNull);
      expect(track.points.first.altitude, 12.5);
      expect(track.points.first.time, DateTime.utc(2026, 11, 29, 2, 0, 1));
    }
  });

  test('đọc tệp có BOM và tiền tố namespace', () {
    const file =
        '\uFEFF<?xml version="1.0"?><g:gpx xmlns:g="urn:x"><g:trk>'
        '<g:type>Cycling</g:type><g:trkseg><g:trkpt lat="21" lon="105">'
        '<g:time>2026-11-29T09:00:00+07:00</g:time></g:trkpt></g:trkseg>'
        '</g:trk></g:gpx>';
    final track = readGpx(bytes(file));
    expect(track.sport, Sport.ride);
    expect(track.points.single.time, DateTime.utc(2026, 11, 29, 2));
    expect(track.points.single.altitude, isNull);
  });

  test('giờ không ghi múi giờ là UTC', () {
    final file = gpx(
      '<trk><trkseg><trkpt lat="1" lon="1"><time>2026-11-29T02:00:00</time>'
      '</trkpt></trkseg></trk>',
    );
    expect(
      readGpx(bytes(file)).points.single.time,
      DateTime.utc(2026, 11, 29, 2),
    );
  });

  test('điểm trùng thời gian vẫn đọc được', () {
    final file = gpx('<trk><trkseg>${point(1)}${point(1)}</trkseg></trk>');
    expect(readGpx(bytes(file)).points, hasLength(2));
  });

  test('mỗi trkseg là một chặng, bỏ trkseg rỗng', () {
    final file = gpx(
      '<trk><trkseg>${point(1)}</trkseg><trkseg/></trk>'
      '<trk><trkseg>${point(2)}</trkseg></trk>',
    );
    expect(readGpx(bytes(file)).points.map((point) => point.leg), [0, 1]);
  });

  test('độ cao hỏng thì coi như không có', () {
    final file = gpx(
      '<trk><trkseg>${point(1, ele: '<ele>NaN</ele>')}</trkseg></trk>',
    );
    expect(readGpx(bytes(file)).points.single.altitude, isNull);
  });

  test('báo đúng loại lỗi', () {
    Uint8List track(String points) =>
        bytes(gpx('<trk><trkseg>$points</trkseg></trk>'));

    expect(() => readGpx(bytes('<gpx')), throwsProblem(GpxProblem.unreadable));
    expect(() => readGpx(bytes('')), throwsProblem(GpxProblem.unreadable));
    expect(
      () => readGpx(bytes('<html/>')),
      throwsProblem(GpxProblem.unreadable),
    );
    expect(() => readGpx(bytes(gpx(''))), throwsProblem(GpxProblem.noTrack));
    expect(
      () => readGpx(track('<trkpt lat="1" lon="1"/>')),
      throwsProblem(GpxProblem.noTime),
    );
    for (final (lat, lng) in [('91', '0'), ('NaN', '0'), ('0', '181')]) {
      expect(
        () => readGpx(track(point(1, lat: lat, lng: lng))),
        throwsProblem(GpxProblem.unreadable),
      );
    }
    expect(
      () => readGpx(Uint8List(maxGpxBytes + 1)),
      throwsProblem(GpxProblem.tooLarge),
    );
  });
}
