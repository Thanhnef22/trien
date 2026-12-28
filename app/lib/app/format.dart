import '../track/track_point.dart';
import 'calendar.dart';

String formatKm(double metres, {int decimals = 1}) =>
    (metres / 1000).toStringAsFixed(decimals).replaceAll('.', ',');

/// Mét chẵn, có dấu chấm ngăn hàng nghìn: 1.124.
String formatMetres(double metres) => metres
    .round()
    .toString()
    .replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => '.');

String formatDuration(Duration duration) {
  final seconds = _pad(duration.inSeconds % 60);
  if (duration.inHours == 0) return '${duration.inMinutes}:$seconds';
  return '${duration.inHours}:${_pad(duration.inMinutes % 60)}:$seconds';
}

/// Phút và giây cho mỗi km; dấu gạch khi chưa đi được quãng nào.
String formatPace(Duration moving, double metres) {
  if (metres <= 0) return '–';
  final seconds = moving.inMilliseconds ~/ metres;
  return '${seconds ~/ 60}:${_pad(seconds % 60)}';
}

String formatSpeed(Duration moving, double metres) {
  if (moving <= Duration.zero) return '–';
  final speed = metres * 3600 / moving.inMilliseconds;
  return speed.toStringAsFixed(1).replaceAll('.', ',');
}

/// Người đạp xe quen đọc tốc độ, người chạy quen đọc pace.
String formatEffort(Sport sport, Duration moving, double metres) =>
    sport == Sport.ride
    ? formatSpeed(moving, metres)
    : formatPace(moving, metres);

String effortUnit(Sport sport) => sport == Sport.ride ? 'km/h' : 'phút/km';

String formatClock(DateTime time) {
  final local = time.toLocal();
  return '${_pad(local.hour)}:${_pad(local.minute)}';
}

String formatDay(DateTime time) {
  final local = time.toLocal();
  return '${_weekdays[local.weekday - 1]}, ${local.day}/${local.month}';
}

/// Hôm nay 07:42, Hôm qua 06:00, hoặc Thứ Sáu, 27/11 16:05.
String formatWhen(DateTime time, DateTime now) {
  final day = dayOf(time);
  final today = dayOf(now);
  final label = day == today
      ? 'Hôm nay'
      : day == DateTime(today.year, today.month, today.day - 1)
      ? 'Hôm qua'
      : formatDay(time);
  return '$label ${formatClock(time)}';
}

/// 5/12/2026.
String formatDate(DateTime day) => '${day.day}/${day.month}/${day.year}';

/// Độ tính từ hướng bắc, theo chiều kim đồng hồ.
String formatHeading(double degrees) => const [
  'bắc',
  'đông bắc',
  'đông',
  'đông nam',
  'nam',
  'tây nam',
  'tây',
  'tây bắc',
][(degrees / 45).round() % 8];

const _weekdays = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ nhật',
];

String _pad(int value) => value.toString().padLeft(2, '0');
