import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' hide ServiceStatus;

import '../track/track_point.dart';

enum LocationProblem { serviceOff, denied, deniedForever, approximateOnly }

abstract interface class LocationSource {
  /// Xin quyền nếu cần. Trả `null` khi đã sẵn sàng.
  Future<LocationProblem?> prepare();

  /// Mở phần cài đặt của máy sửa được [problem].
  Future<void> openSettings(LocationProblem problem);

  /// Lỗi trong luồng nghĩa là đang mất GPS, chưa phải kết thúc.
  Stream<TrackPoint> watch(Sport sport);
}

class GeolocatorSource implements LocationSource {
  const GeolocatorSource();

  @override
  Future<LocationProblem?> prepare() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    switch (permission) {
      case LocationPermission.deniedForever:
        return LocationProblem.deniedForever;
      case LocationPermission.denied || LocationPermission.unableToDetermine:
        return LocationProblem.denied;
      case LocationPermission.whileInUse || LocationPermission.always:
        break;
    }
    if (await Geolocator.getLocationAccuracy() ==
        LocationAccuracyStatus.reduced) {
      return LocationProblem.approximateOnly;
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationProblem.serviceOff;
    }
    // Bị từ chối vẫn ghi được, chỉ là không thấy thông báo.
    await Permission.notification.request();
    return null;
  }

  @override
  Future<void> openSettings(LocationProblem problem) =>
      problem == LocationProblem.serviceOff
      ? Geolocator.openLocationSettings()
      : Geolocator.openAppSettings();

  /// Android bỏ đăng ký khi vị trí bị tắt, nên phải tự đăng ký lại. Android
  /// cũng cấm bắt đầu ghi khi app đang ẩn, nên lúc đó phải chờ app hiện lại.
  @override
  Stream<TrackPoint> watch(Sport sport) {
    late final StreamController<TrackPoint> points;
    StreamSubscription<TrackPoint>? positions;
    StreamSubscription<ServiceStatus>? status;
    AppLifecycleListener? lifecycle;
    var lost = false;

    void listen() => positions = _positions().listen(
      points.add,
      onError: (Object error) {
        lost = true;
        points.addError(error);
      },
    );
    Future<void> listenAgain() async {
      if (!lost || _hidden) return;
      lost = false;
      await positions?.cancel();
      if (points.hasListener) listen();
    }

    points = StreamController(
      onListen: () {
        listen();
        status = Geolocator.getServiceStatusStream()
            .where((status) => status == ServiceStatus.enabled)
            .listen((_) => listenAgain());
        lifecycle = AppLifecycleListener(onResume: listenAgain);
      },
      onCancel: () async {
        lifecycle?.dispose();
        await status?.cancel();
        await positions?.cancel();
      },
    );
    return points.stream;
  }

  static bool get _hidden => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => true,
    _ => false,
  };

  static Stream<TrackPoint> _positions() =>
      Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.best,
          intervalDuration: const Duration(seconds: 1),
          maxUpdateAge: Duration.zero,
          useMSLAltitude: true,
          // Đường mặc định đi qua Google, và báo lỗi ngay nếu người dùng tắt
          // "Độ chính xác vị trí của Google" dù GPS vẫn bật.
          forceLocationManager: true,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Triền đang ghi buổi tập',
            notificationText: 'Chạm để mở lại',
            notificationChannelName: 'Ghi buổi tập',
            notificationIcon: AndroidResource(
              name: 'ic_notification',
              defType: 'drawable',
            ),
            enableWakeLock: true,
            setOngoing: true,
          ),
        ),
      ).map(
        (position) => TrackPoint(
          lat: position.latitude,
          lng: position.longitude,
          altitude: position.hasAltitude ? position.altitude : null,
          // Không rõ sai số thì coi như không đáng tin.
          accuracy: position.hasAccuracy ? position.accuracy : double.infinity,
          time: position.timestamp.toUtc(),
        ),
      );
}
