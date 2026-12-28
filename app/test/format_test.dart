import 'package:flutter_test/flutter_test.dart';
import 'package:trien/app/format.dart';
import 'package:trien/track/track_point.dart';

void main() {
  test('quãng đường dùng dấu phẩy và một chữ số lẻ', () {
    expect(formatKm(18640), '18,6');
    expect(formatKm(0), '0,0');
  });

  test('thời gian chỉ hiện giờ khi từ một giờ trở lên', () {
    expect(formatDuration(const Duration(minutes: 7, seconds: 5)), '7:05');
    expect(
      formatDuration(const Duration(hours: 2, minutes: 14, seconds: 8)),
      '2:14:08',
    );
  });

  test('pace làm tròn xuống giây', () {
    expect(formatPace(const Duration(minutes: 30), 5000), '6:00');
    expect(formatPace(const Duration(milliseconds: 359900), 1000), '5:59');
  });

  test('chưa có quãng đường thì không có pace', () {
    expect(formatPace(const Duration(minutes: 30), 0), '–');
  });

  test('giờ và ngày theo giờ địa phương', () {
    final time = DateTime(2026, 11, 29, 9, 5);
    expect(formatClock(time), '09:05');
    expect(formatClock(time.toUtc()), '09:05');
    expect(formatDay(time), 'Chủ nhật, 29/11');
    expect(formatDay(DateTime(2026, 11, 30).toUtc()), 'Thứ Hai, 30/11');
  });

  test('hướng đi', () {
    expect(formatHeading(0), 'bắc');
    expect(formatHeading(50), 'đông bắc');
    expect(formatHeading(180), 'nam');
    expect(formatHeading(-90), 'tây');
    expect(formatHeading(350), 'bắc');
    expect(formatDate(DateTime(2026, 12, 5)), '5/12/2026');
  });

  test('mét có dấu ngăn hàng nghìn', () {
    expect(formatMetres(0), '0');
    expect(formatMetres(999.6), '1.000');
    expect(formatMetres(1124), '1.124');
    expect(formatMetres(-1234567), '-1.234.567');
  });

  test('đạp xe dùng km/h, chạy dùng pace', () {
    const hour = Duration(hours: 1);
    expect(formatEffort(Sport.ride, hour, 24500), '24,5');
    expect(formatEffort(Sport.run, hour, 12000), '5:00');
    expect(formatEffort(Sport.ride, Duration.zero, 0), '–');
    expect(formatKm(325, decimals: 2), '0,33');
  });

  test('ngày gần đây đọc là hôm nay, hôm qua', () {
    final now = DateTime(2026, 11, 29, 0, 30);
    expect(formatWhen(DateTime(2026, 11, 29, 0, 5), now), 'Hôm nay 00:05');
    expect(formatWhen(DateTime(2026, 11, 28, 23, 50), now), 'Hôm qua 23:50');
    expect(
      formatWhen(DateTime(2026, 11, 27, 16, 5), now),
      'Thứ Sáu, 27/11 16:05',
    );
  });
}
