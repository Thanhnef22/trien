import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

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

  @override
  Stream<TrackPoint> watch(Sport sport) =>
      Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.best,
          intervalDuration: const Duration(seconds: 1),
          maxUpdateAge: Duration.zero,
          useMSLAltitude: true,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Triền đang ghi buổi tập',
            notificationText: 'Chạm để mở lại',
            notificationChannelName: 'Ghi buổi tập',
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
