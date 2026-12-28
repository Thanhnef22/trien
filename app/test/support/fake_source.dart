import 'dart:async';

import 'package:trien/recording/location_source.dart';
import 'package:trien/track/track_point.dart';

class FakeSource implements LocationSource {
  LocationProblem? problem;
  LocationProblem? opened;
  int watched = 0;

  /// Vị trí trả cho [current]; trống thì không bắt được GPS.
  TrackPoint? here;
  int asked = 0;
  StreamController<TrackPoint>? _points;

  bool get watching => _points?.hasListener ?? false;

  @override
  Future<LocationProblem?> prepare() async => problem;

  @override
  Future<void> openSettings(LocationProblem problem) async => opened = problem;

  @override
  Future<TrackPoint> current() async {
    asked++;
    if (problem != null || here == null) throw LocationUnavailable(problem);
    return here!;
  }

  @override
  Stream<TrackPoint> watch(Sport sport) {
    watched++;
    return (_points = StreamController(sync: true)).stream;
  }

  void emit(TrackPoint point) => _points!.add(point);
  void fail() => _points!.addError(StateError('GPS tắt'));
  void end() => _points!.close();
}
