import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trien/recording/location_source.dart';
import 'package:trien/track/track_point.dart';

class FakeGeolocator extends GeolocatorPlatform {
  final requests = <LocationSettings?>[];
  final status = StreamController<ServiceStatus>.broadcast();
  late StreamController<Position> positions;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    requests.add(locationSettings);
    positions = StreamController();
    return positions.stream;
  }

  var permission = LocationPermission.whileInUse;
  var enabled = true;
  Position? now;
  Position? last;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<bool> isLocationServiceEnabled() async => enabled;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => now ?? (throw TimeoutException('GPS'));

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => last;

  @override
  Stream<ServiceStatus> getServiceStatusStream() => status.stream;
}

Position position(double latitude) => Position(
  latitude: latitude,
  longitude: 105,
  timestamp: DateTime.utc(2026, 11, 29),
  accuracy: 5,
  altitude: 10,
  altitudeAccuracy: 1,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  late FakeGeolocator geolocator;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => GeolocatorPlatform.instance = geolocator = FakeGeolocator());

  test('lấy GPS thẳng từ Android, không cần dịch vụ của Google', () async {
    final subscription = const GeolocatorSource()
        .watch(Sport.run)
        .listen((_) {});
    await pumpEventQueue();
    final settings = geolocator.requests.single! as AndroidSettings;
    expect(settings.forceLocationManager, isTrue);
    await subscription.cancel();
  });

  group('hỏi vị trí một lần', () {
    Matcher unavailable(LocationProblem? problem) => throwsA(
      isA<LocationUnavailable>().having((it) => it.problem, '', problem),
    );
    Future<TrackPoint> current() => const GeolocatorSource().current();

    test('trả vị trí đang có', () async {
      geolocator.now = position(21);
      expect((await current()).lat, 21);
    });

    test('chờ quá lâu thì dùng vị trí gần nhất', () async {
      geolocator.last = position(22);
      expect((await current()).lat, 22);
      geolocator.last = null;
      await expectLater(current(), unavailable(null));
    });

    test('chưa có quyền hoặc vị trí đang tắt', () async {
      geolocator.now = position(21);
      geolocator.permission = LocationPermission.denied;
      await expectLater(current(), unavailable(LocationProblem.denied));
      geolocator.permission = LocationPermission.deniedForever;
      await expectLater(current(), unavailable(LocationProblem.deniedForever));
      geolocator
        ..permission = LocationPermission.whileInUse
        ..enabled = false;
      await expectLater(current(), unavailable(LocationProblem.serviceOff));
    });
  });

  test('tắt rồi bật vị trí thì tự nhận lại điểm', () async {
    final seen = <double>[];
    var errors = 0;
    final subscription = const GeolocatorSource()
        .watch(Sport.run)
        .listen((point) => seen.add(point.lat), onError: (_) => errors++);
    await pumpEventQueue();
    geolocator.positions.add(position(21));
    await pumpEventQueue();

    geolocator.positions.addError(const LocationServiceDisabledException());
    geolocator.status.add(ServiceStatus.disabled);
    await pumpEventQueue();
    expect(errors, 1);
    expect(geolocator.requests, hasLength(1));

    geolocator.status.add(ServiceStatus.enabled);
    geolocator.status.add(ServiceStatus.enabled);
    await pumpEventQueue();
    expect(geolocator.requests, hasLength(2));
    geolocator.positions.add(position(22));
    await pumpEventQueue();
    expect(seen, [21, 22]);

    await subscription.cancel();
    expect(geolocator.positions.hasListener, isFalse);
    expect(geolocator.status.hasListener, isFalse);
  });

  test('bật vị trí khi app đang ẩn thì chờ app hiện lại mới đăng ký', () async {
    final binding = TestWidgetsFlutterBinding.instance;
    void go(List<AppLifecycleState> states) =>
        states.forEach(binding.handleAppLifecycleStateChanged);
    final subscription = const GeolocatorSource()
        .watch(Sport.run)
        .listen((_) {}, onError: (_) {});
    await pumpEventQueue();
    go([.resumed, .inactive, .hidden, .paused]);
    geolocator.positions.addError(const LocationServiceDisabledException());
    geolocator.status.add(ServiceStatus.enabled);
    await pumpEventQueue();
    expect(geolocator.requests, hasLength(1));

    go([.hidden, .inactive, .resumed]);
    await pumpEventQueue();
    expect(geolocator.requests, hasLength(2));
    // GPS vẫn tốt thì mở lại app không đăng ký thêm.
    go([.inactive, .resumed]);
    await pumpEventQueue();
    expect(geolocator.requests, hasLength(2));
    await subscription.cancel();
  });
}
