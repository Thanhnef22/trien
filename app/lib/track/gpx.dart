import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'track_point.dart';

const maxGpxBytes = 20 * 1024 * 1024;

const _sportTypes = {
  Sport.run: 'running',
  Sport.ride: 'cycling',
  Sport.hike: 'hiking',
};

class GpxTrack {
  const GpxTrack({this.name, this.sport, required this.points});

  final String? name;

  /// Trống khi tệp không ghi môn mà app biết.
  final Sport? sport;
  final List<TrackPoint> points;
}

enum GpxProblem { tooLarge, unreadable, noTrack, noTime }

class GpxException implements Exception {
  const GpxException(this.problem);

  final GpxProblem problem;

  @override
  String toString() => 'GpxException: ${problem.name}';
}

/// Đọc GPX 1.0 và 1.1. Mỗi `trkseg` thành một chặng.
GpxTrack readGpx(Uint8List bytes) {
  if (bytes.length > maxGpxBytes) throw const GpxException(GpxProblem.tooLarge);
  final XmlElement root;
  try {
    root = XmlDocument.parse(utf8.decode(bytes, allowMalformed: true))
        .rootElement;
  } on Object {
    throw const GpxException(GpxProblem.unreadable);
  }
  if (root.localName != 'gpx') throw const GpxException(GpxProblem.unreadable);

  final tracks = _children(root, 'trk').toList();
  final points = <TrackPoint>[];
  var leg = 0;
  for (final segment in tracks.expand((track) => _children(track, 'trkseg'))) {
    final before = points.length;
    for (final element in _children(segment, 'trkpt')) {
      points.add(_readPoint(element, leg));
    }
    if (points.length > before) leg++;
  }
  if (points.isEmpty) throw const GpxException(GpxProblem.noTrack);

  final type = _text(tracks.first, 'type')?.toLowerCase();
  return GpxTrack(
    name: _text(tracks.first, 'name'),
    sport: _sportTypes.entries
        .where((entry) => entry.value == type)
        .firstOrNull
        ?.key,
    points: points,
  );
}

TrackPoint _readPoint(XmlElement element, int leg) {
  final lat = double.tryParse(element.getAttribute('lat') ?? '');
  final lng = double.tryParse(element.getAttribute('lon') ?? '');
  // NaN không thỏa phép so sánh nào nên cũng bị loại ở đây.
  if (lat == null || lng == null || !(lat.abs() <= 90 && lng.abs() <= 180)) {
    throw const GpxException(GpxProblem.unreadable);
  }
  final timeText = _text(element, 'time');
  if (timeText == null) throw const GpxException(GpxProblem.noTime);
  final time = DateTime.tryParse(timeText);
  if (time == null) throw const GpxException(GpxProblem.unreadable);
  final altitude = double.tryParse(_text(element, 'ele') ?? '');
  return TrackPoint(
    lat: lat,
    lng: lng,
    altitude: altitude != null && altitude.isFinite ? altitude : null,
    accuracy: 0,
    time: time.isUtc ? time : _asUtc(time),
    leg: leg,
  );
}

/// Chuẩn GPX dùng UTC, nên giờ thiếu múi giờ không phải giờ địa phương.
DateTime _asUtc(DateTime time) => DateTime.utc(
  time.year,
  time.month,
  time.day,
  time.hour,
  time.minute,
  time.second,
  time.millisecond,
);

/// Tìm theo tên cục bộ, vì mỗi app ghi namespace một kiểu.
Iterable<XmlElement> _children(XmlElement parent, String name) =>
    parent.childElements.where((element) => element.localName == name);

String? _text(XmlElement parent, String name) {
  final text = _children(parent, name).firstOrNull?.innerText.trim();
  return text == null || text.isEmpty ? null : text;
}

String writeGpx({
  required String name,
  required Sport sport,
  required List<TrackPoint> points,
}) {
  final legs = <int, List<TrackPoint>>{};
  for (final point in points) {
    (legs[point.leg] ??= []).add(point);
  }
  final builder = XmlBuilder()
    ..processing('xml', 'version="1.0" encoding="UTF-8"');
  builder.element(
    'gpx',
    attributes: {
      'version': '1.1',
      'creator': 'Trien',
      'xmlns': 'http://www.topografix.com/GPX/1/1',
    },
    nest: () => builder.element(
      'trk',
      nest: () {
        builder.element('name', nest: name);
        builder.element('type', nest: _sportTypes[sport]);
        for (final leg in legs.values) {
          builder.element('trkseg', nest: () => leg.forEach(builder._point));
        }
      },
    ),
  );
  return builder.buildDocument().toXmlString();
}

extension on XmlBuilder {
  void _point(TrackPoint point) => element(
    'trkpt',
    attributes: {
      'lat': point.lat.toStringAsFixed(7),
      'lon': point.lng.toStringAsFixed(7),
    },
    nest: () {
      if (point.altitude case final altitude?) {
        element('ele', nest: altitude.toString());
      }
      element('time', nest: point.time.toUtc().toIso8601String());
    },
  );
}
