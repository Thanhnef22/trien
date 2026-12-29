import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/activity_store.dart';
import '../race/coach.dart';
import '../track/track_accumulator.dart';
import '../track/track_point.dart';
import 'location_source.dart';

enum RecordingPhase { idle, recording, paused }

enum GpsSignal { searching, good, off }

const _silence = Duration(seconds: 10);
const _retry = Duration(seconds: 3);

class RecordingController extends ChangeNotifier {
  RecordingController(
    this._store,
    this._source, {
    this._now = DateTime.now,
    this._coach,
  });

  final ActivityStore _store;
  final LocationSource _source;
  final DateTime Function() _now;
  final Coach? _coach;

  RecordingPhase _phase = RecordingPhase.idle;
  GpsSignal _signal = GpsSignal.searching;
  bool _saveFailed = false;
  String? _id;
  TrackAccumulator? _track;
  int _leg = 0;
  DateTime? _legStart;
  Duration _finishedLegs = Duration.zero;

  StreamSubscription<TrackPoint>? _points;
  Timer? _timer;
  Future<void> _queue = Future.value();
  bool _disposed = false;

  LocationSource get location => _source;
  RecordingPhase get phase => _phase;
  GpsSignal get signal => _signal;
  Sport? get sport => _track?.sport;
  LiveRace? get race => _coach?.race;
  double get distanceM => _track?.distanceM ?? 0;

  /// Điểm GPS gần nhất không lưu được vào máy.
  bool get saveFailed => _saveFailed;

  /// Không gồm lúc tạm dừng.
  Duration get moving {
    final start = _legStart;
    if (start == null) return _finishedLegs;
    final leg = _now().difference(start);
    return leg.isNegative ? _finishedLegs : _finishedLegs + leg;
  }

  bool get tooShort => distanceM < 100 || moving < const Duration(minutes: 1);

  Future<void> openSettings(LocationProblem problem) =>
      _source.openSettings(problem);

  /// Không làm gì nếu đã có buổi tập.
  Future<LocationProblem?> start(Sport sport) => _inOrder(() async {
    if (_phase != RecordingPhase.idle) return null;
    if (await _source.prepare() case final problem?) return problem;
    final now = _now();
    _id = await _store.start(sport, now);
    _track = TrackAccumulator(sport);
    _coach?.begin(sport);
    _leg = 0;
    _finishedLegs = Duration.zero;
    _record(now);
    return null;
  });

  Future<void> pause() async {
    if (_phase != RecordingPhase.recording) return;
    final now = _now();
    _finishedLegs = moving;
    _legStart = null;
    _phase = RecordingPhase.paused;
    _stopListening();
    notifyListeners();
    await _inOrder(() => _store.endLeg(_id!, _leg, now));
  }

  Future<LocationProblem?> resume() => _inOrder(() async {
    if (_phase != RecordingPhase.paused) return null;
    if (await _source.prepare() case final problem?) return problem;
    final now = _now();
    await _store.startLeg(_id!, _leg + 1, now);
    _leg++;
    _record(now);
    return null;
  });

  /// Trả id của buổi vừa lưu.
  Future<String> finish() async {
    await pause();
    return _inOrder(() async {
      final id = _id;
      if (id == null) throw StateError('Không có buổi tập nào');
      await _store.finish(id, _now());
      _reset();
      return id;
    });
  }

  Future<void> discard() async {
    await pause();
    await _inOrder(() async {
      final id = _id;
      if (id == null) return;
      await _store.delete(id);
      _reset();
    });
  }

  /// Gọi một lần khi mở app. Trả `true` nếu có buổi dang dở.
  Future<bool> restore() => _inOrder(() async {
    if (_phase != RecordingPhase.idle) return false;
    final open = await _store.recoverOpen();
    if (open == null) return false;
    _id = open.activity.id;
    final track = _track = TrackAccumulator(open.activity.sport);
    _coach?.begin(track.sport);
    for (final point in open.points) {
      if (track.add(point)) _coach?.add(point, track.kept.last, aloud: false);
    }
    _leg = open.lastLeg;
    _finishedLegs = open.moving;
    _phase = RecordingPhase.paused;
    _notify();
    return true;
  });

  /// Mọi thao tác và mọi điểm GPS đi qua một hàng đợi, nên tạm dừng hay kết
  /// thúc luôn chờ các điểm đã nhận được lưu xong.
  Future<T> _inOrder<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  void _record(DateTime now) {
    if (_disposed) return;
    _legStart = now;
    _phase = RecordingPhase.recording;
    _signal = GpsSignal.searching;
    _listen();
    notifyListeners();
  }

  void _listen() {
    _waitForSignal();
    _points = _source
        .watch(_track!.sport)
        .listen(
          _onPoint,
          // Giữ nguyên đăng ký: hủy sẽ tắt dịch vụ nền, và Android có thể
          // không cho bật lại khi app đang ẩn. GPS bật lại thì điểm lại về.
          onError: (_) => _lostGps(),
          onDone: () {
            _lostGps();
            _timer = Timer(_retry, _listen);
          },
        );
  }

  void _lostGps() {
    _timer?.cancel();
    _signal = GpsSignal.off;
    notifyListeners();
  }

  void _waitForSignal() {
    _timer?.cancel();
    _timer = Timer(_silence, () {
      _signal = GpsSignal.searching;
      notifyListeners();
    });
  }

  void _onPoint(TrackPoint raw) {
    if (raw.accuracy <= maxAccuracyM) {
      _signal = GpsSignal.good;
      _waitForSignal();
    }
    final point = TrackPoint(
      lat: raw.lat,
      lng: raw.lng,
      altitude: raw.altitude,
      accuracy: raw.accuracy,
      time: raw.time,
      leg: _leg,
    );
    unawaited(_inOrder(() => _save(point)));
  }

  Future<void> _save(TrackPoint point) async {
    try {
      await _store.addPoint(_id!, point);
      final track = _track!;
      if (track.add(point)) _coach?.add(point, track.kept.last);
      _saveFailed = false;
    } on Object {
      _saveFailed = true;
    }
    _notify();
  }

  void _stopListening() {
    _timer?.cancel();
    unawaited(_points?.cancel());
    _points = null;
  }

  void _reset() {
    _id = null;
    _track = null;
    _coach?.end();
    _finishedLegs = Duration.zero;
    _saveFailed = false;
    _phase = RecordingPhase.idle;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopListening();
    super.dispose();
  }
}
