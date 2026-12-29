import '../account/api_client.dart';
import '../track/track_point.dart';

enum EffortStatus { off, pending, done, failed }

/// Một lần chạy hết một đoạn đường trong một buổi tập.
class SegmentEffort {
  SegmentEffort.fromJson(Map<String, dynamic> json)
    : segmentId = json['segmentId'] as String,
      segmentName = json['segmentName'] as String,
      elapsed = Duration(seconds: json['elapsedS'] as int);

  final String segmentId;
  final String segmentName;

  /// Gồm cả lúc tạm dừng.
  final Duration elapsed;
}

class ActivityEfforts {
  ActivityEfforts.fromJson(Map<String, dynamic> json)
    : status = EffortStatus.values.byName(json['status'] as String),
      efforts = _list(json['efforts'], SegmentEffort.fromJson);

  final EffortStatus status;
  final List<SegmentEffort> efforts;
}

/// Một dòng trên bảng xếp hạng.
class Standing {
  Standing.fromJson(Map<String, dynamic> json)
    : place = json['place'] as int,
      name = json['name'] as String?,
      isMe = json['isMe'] as bool? ?? true,
      elapsed = Duration(seconds: json['elapsedS'] as int),
      date = DateTime.parse(json['date'] as String);

  final int place;

  /// Trống ở dòng riêng của người xem.
  final String? name;
  final bool isMe;
  final Duration elapsed;
  final DateTime date;
}

class MyEffort {
  MyEffort.fromJson(Map<String, dynamic> json)
    : activityId = json['activityId'] as String,
      elapsed = Duration(seconds: json['elapsedS'] as int),
      date = DateTime.parse(json['date'] as String);

  final String activityId;
  final Duration elapsed;
  final DateTime date;
}

class SegmentSummary {
  SegmentSummary.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      sport = Sport.values.byName(json['sport'] as String),
      lengthM = (json['lengthM'] as num).toDouble(),
      start = TrackPoint(
        lat: (json['startLat'] as num).toDouble(),
        lng: (json['startLng'] as num).toDouble(),
        accuracy: 0,
        time: DateTime.utc(2000),
      );

  final String id;
  final String name;
  final Sport sport;
  final double lengthM;

  /// Chỉ dùng vị trí.
  final TrackPoint start;
}

class SegmentDetail {
  SegmentDetail.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      sport = Sport.values.byName(json['sport'] as String),
      lengthM = (json['lengthM'] as num).toDouble(),
      points = [
        for (final point in (json['points'] as List).cast<List<dynamic>>())
          (
            lat: (point[0] as num).toDouble(),
            lng: (point[1] as num).toDouble(),
            altitude: (point[2] as num?)?.toDouble(),
          ),
      ],
      creatorName = json['creatorName'] as String?,
      canDelete = json['canDelete'] as bool,
      matching = json['matching'] as bool,
      leaderboard = _list(json['leaderboard'], Standing.fromJson),
      me = switch (json['me']) {
        final Map<String, dynamic> me => Standing.fromJson(me),
        _ => null,
      },
      myEfforts = _list(json['myEfforts'], MyEffort.fromJson);

  final String id;
  final String name;
  final Sport sport;
  final double lengthM;
  final List<({double lat, double lng, double? altitude})> points;

  /// Trống khi người tạo đã xóa tài khoản.
  final String? creatorName;
  final bool canDelete;

  /// Các buổi có từ trước còn đang được so với đoạn này.
  final bool matching;
  final List<Standing> leaderboard;
  final Standing? me;
  final List<MyEffort> myEfforts;
}

/// Kỷ lục của người dùng trên một đoạn, và buổi tập có kỷ lục đó.
class SegmentRecord {
  SegmentRecord.fromJson(Map<String, dynamic> json)
    : segmentId = json['id'] as String,
      name = json['name'] as String,
      sport = Sport.values.byName(json['sport'] as String),
      points = (json['points'] as List).cast(),
      activityId = json['activityId'] as String,
      startedAt = DateTime.parse(json['startedAt'] as String),
      finishedAt = DateTime.parse(json['finishedAt'] as String);

  final String segmentId;
  final String name;
  final Sport sport;

  /// `[vĩ độ, kinh độ, độ cao]` như máy chủ trả về.
  final List<List<dynamic>> points;
  final String activityId;
  final DateTime startedAt;
  final DateTime finishedAt;
}

List<T> _list<T>(Object? json, T Function(Map<String, dynamic>) read) => [
  for (final item in json! as List) read(item as Map<String, dynamic>),
];

class SegmentApi {
  const SegmentApi(this._api);

  final ApiClient _api;

  Future<ActivityEfforts> effortsOf(String activityId) async =>
      ActivityEfforts.fromJson(
        (await _api.send('GET', '/activities/$activityId/efforts'))!,
      );

  /// Gửi lại cùng [id] thì nhận đoạn đã tạo, không tạo đoạn thứ hai.
  Future<SegmentDetail> create({
    required String id,
    required String activityId,
    required String name,
    required double fromM,
    required double toM,
  }) async => SegmentDetail.fromJson(
    (await _api.send(
      'POST',
      '/segments',
      body: {
        'id': id,
        'activityId': activityId,
        'name': name,
        'fromM': fromM,
        'toM': toM,
      },
    ))!,
  );

  /// Trong 10 km, gần trước. Chỉ gửi vị trí đã làm tròn, sai khoảng 1 km.
  Future<List<SegmentSummary>> near(double lat, double lng) async => _list(
    (await _api.send(
      'GET',
      '/segments?near=${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}',
    ))!['segments'],
    SegmentSummary.fromJson,
  );

  Future<List<SegmentRecord>> records() async => _list(
    (await _api.send('GET', '/segments/records'))!['records'],
    SegmentRecord.fromJson,
  );

  Future<SegmentDetail> read(String id) async =>
      SegmentDetail.fromJson((await _api.send('GET', '/segments/$id'))!);

  Future<void> delete(String id) => _api.send('DELETE', '/segments/$id');
}
