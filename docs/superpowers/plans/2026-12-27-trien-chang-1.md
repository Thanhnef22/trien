# Triền chặng 1: kế hoạch thực hiện

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App Android ghi buổi chạy, đạp xe, leo núi bằng GPS, khôi phục khi bị tắt, xem lại bằng dải địa hình 3D, nhập và xuất GPX, không cần mạng.

**Architecture:** GPS đi qua `LocationSource` vào `RecordingController`, ghi từng điểm gốc vào SQLite, rồi mới cập nhật màn hình. `TrackAccumulator` là bộ lọc và tính số liệu duy nhất, dùng chung cho lúc ghi, lúc xem lại và GPX. Hình 3D tách thành phần tính hình (hàm thuần) và phần vẽ (`CustomPainter`).

**Tech Stack:** Flutter 3.47.4, Dart 3.13.3, drift 2.36, geolocator 14.2, xml 7.1, file_selector 1.1, share_plus 13.3, permission_handler 13.1.

**Spec:** `docs/superpowers/specs/2026-12-27-trien-design.md` (mục 4, 5, 6, 10, 11)

## Global Constraints

- Mã nằm ở `trien/app`; repo git ở `trien`, đẩy lên `github.com/Thanhnef22/trien`. Mỗi task một nhánh và một pull request; Claude merge vào `main` khi CI xanh (chủ dự án cho phép 28/12/2026).
- Mã ứng dụng Android: `com.trien.app`. Tên hiển thị: `Triền`.
- `xml` giữ ở `>=7.1.0 <7.2.0`: từ 7.2 cần Dart 3.14.
- Chữ trên giao diện là tiếng Việt, số thập phân dùng dấu phẩy (`18,6`).
- Mọi màu, cỡ chữ, bo góc lấy từ `lib/app/theme.dart`. Không dùng emoji làm biểu tượng.
- Vùng chạm tối thiểu 48×48. Chữ phóng to 1,3 lần không bị cắt.
- Thời gian lưu dạng mili giây UTC; ngày của buổi tập là ngày địa phương lúc bắt đầu.
- Không thêm thư viện quản lý trạng thái hay vẽ biểu đồ.
- Lệnh chạy trong `trien/app` trừ khi ghi khác.

## Review Focus

1. **Điểm GPS đầu tiên sai xa:** các điểm đúng phía sau không được bị loại mãi, quãng đường không cộng cú nhảy. (Task 2)
2. **Độ cao đổi mốc giữa buổi:** `geolocator` có thể trả ellipsoid trước, mực nước biển sau, lệch khoảng 30 m. Không được thành 30 m leo. (Task 2)
3. **Tắt GPS hoặc thu hồi quyền khi đang ghi:** buổi tập giữ nguyên, màn hình báo rõ, bật lại thì ghi tiếp. (Task 5)
4. **Kết thúc khi chưa nhận điểm nào:** không lỗi chia cho 0, vẫn hỏi lưu hay bỏ. (Task 5, 7)
5. **GPX từ app khác:** có BOM, tiền tố namespace, điểm trùng thời gian. Vẫn đọc được. (Task 3)

## Giới hạn đã biết

Service của `geolocator` giữ app sống khi tắt màn hình hoặc chuyển app. Nếu người dùng **vuốt app khỏi danh sách gần đây**, Android hủy Flutter và việc ghi dừng lại; mở app sẽ khôi phục được buổi đó. Ghi tiếp trong trường hợp này cần một service Kotlin riêng, không nằm trong chặng 1. README phải nói rõ.

## Cấu trúc tệp

```text
app/lib/
  main.dart                        khởi tạo và nối các phần
  app/theme.dart                   màu, chữ, khoảng cách
  app/theme_controller.dart        sáng/tối, lưu bằng shared_preferences
  app/shell.dart                   thanh điều hướng, nút bắt đầu
  app/format.dart                  định dạng quãng đường, giờ, pace, ngày
  track/track_point.dart           Sport, TrackPoint
  track/track_accumulator.dart     lọc điểm, quãng đường
  track/track_summary.dart         độ cao, tổng leo, pace từng km
  track/gpx.dart                   đọc và ghi GPX
  data/database.dart               bảng Drift
  data/activity_store.dart         mọi thao tác đọc ghi buổi tập
  recording/location_source.dart   giao diện GPS và bản geolocator
  recording/recording_controller.dart
  ribbon/ribbon_scene.dart         tính hình dải 3D
  ribbon/ribbon_view.dart          vẽ và xoay
  month/month_scene.dart           tính hình cột tháng
  month/month_view.dart
  screens/ today, record, logbook, detail, month, data (mỗi màn hình một tệp)
```

---

### Task 1: Khung app, giao diện gốc và CI

**Files:**
- Create: `app/` bằng `flutter create`, `app/lib/app/theme.dart`, `app/lib/app/theme_controller.dart`, `app/lib/app/format.dart`, `.github/workflows/ci.yml`, `.gitignore`
- Test: `app/test/format_test.dart`, `app/test/theme_test.dart`

**Interfaces:**
- Produces:
  - `class TrienColors extends ThemeExtension<TrienColors>` với `canvas, sky, sunGlow, surface, well, hairline, plinthSide, ink, secondary, tertiary, shadowTint, runLow, runHigh, rideLow, rideHigh, hikeLow, hikeHigh`
  - `abstract final class TrienText` với `heroFigure, screenTitle, cardFigure, outingName, rowTitle, metric, legend, dataMono, body, caption, tab` (đều là `TextStyle`)
  - `abstract final class TrienTheme { static ThemeData light; static ThemeData dark; }`
  - `class ThemeController extends ChangeNotifier { ThemeController(SharedPreferences); ThemeMode mode; Future<void> setMode(ThemeMode); }`
  - `String formatKm(double metres)`, `String formatDuration(Duration)`, `String formatPace(Duration moving, double metres)`, `String formatClock(DateTime)`, `String formatDay(DateTime)`

- [ ] **Step 1: Tạo repo và app**

Repo đã có sẵn. Trong `trien`: `flutter create app --org com.trien --project-name trien --platforms android`. Sửa `applicationId` và `namespace` thành `com.trien.app`, chuyển `MainActivity.kt` theo. Xóa `test/widget_test.dart`.

- [ ] **Step 2: Lấy font và thông số thiết kế**

Đặt vào `app/assets/fonts/` cùng tệp giấy phép OFL của từng font:
- Barlow Condensed Bold, ExtraBold: `github.com/google/fonts`, thư mục `ofl/barlowcondensed`
- JetBrains Mono Medium, SemiBold: `github.com/JetBrains/JetBrainsMono`, thư mục `fonts/ttf`
- Inter Regular, SemiBold: chép từ `flutter_qlct/assets/fonts`

Tải `https://stringers.io/styles/cards/ribbon-relief.md` thành `trien/DESIGN.md` và thêm vào `.gitignore`: chưa rõ giấy phép nên không đưa lên repo.

- [ ] **Step 3: Viết test, chạy để thấy lỗi**

```dart
test('định dạng số liệu', () {
  expect(formatKm(18640), '18,6');
  expect(formatKm(0), '0,0');
  expect(formatDuration(const Duration(minutes: 7, seconds: 5)), '7:05');
  expect(formatDuration(const Duration(hours: 2, minutes: 14, seconds: 8)), '2:14:08');
  expect(formatPace(const Duration(minutes: 30), 5000), '6:00');
  expect(formatPace(const Duration(minutes: 30), 0), '–');
});

test('chữ chính đủ tương phản ở cả hai chế độ', () {
  for (final theme in [TrienTheme.light, TrienTheme.dark]) {
    final c = theme.extension<TrienColors>()!;
    expect(contrast(c.ink, c.canvas), greaterThanOrEqualTo(4.5));
    expect(contrast(c.secondary, c.surface), greaterThanOrEqualTo(4.5));
  }
});
```

`contrast` là hàm nhỏ trong tệp test, dùng `Color.computeLuminance`. Run: `flutter test` → FAIL vì chưa có hàm.

- [ ] **Step 4: Viết theme và định dạng**

Màu và cỡ chữ lấy đúng bảng `colors`, `typography`, `rounded`, `spacing` trong `DESIGN.md`. SF Pro Condensed → Barlow Condensed, SF Mono → JetBrains Mono, SF Pro → Inter. Pace làm tròn xuống giây.

- [ ] **Step 5: CI**

`ci.yml`: Flutter 3.47.4, thư mục `app`, chạy `flutter pub get`, `flutter analyze`, `flutter test`.

- [ ] **Step 6: Kiểm tra và commit**

Run: `flutter analyze` → `No issues found!`; `flutter test` → PASS; `flutter build apk --debug` → tạo được APK.
Commit: `feat(app): khung app và giao diện gốc`

---

### Task 2: Lọc GPS và tính số liệu

**Files:**
- Create: `app/lib/track/track_point.dart`, `track_accumulator.dart`, `track_summary.dart`
- Test: `app/test/track/track_accumulator_test.dart`, `track_summary_test.dart`, `app/test/support/tracks.dart`

**Interfaces:**
- Produces:

```dart
enum Sport { run(12), ride(30), hike(6); const Sport(this.maxSpeed); final double maxSpeed; }

class TrackPoint {
  const TrackPoint({required this.lat, required this.lng, this.altitude,
      required this.accuracy, required this.time, this.leg = 0});
}

double distanceBetween(TrackPoint a, TrackPoint b); // haversine, R = 6371000

class KeptPoint { final TrackPoint point; final double distanceM; final int movingMs; final int part; }

class TrackAccumulator {
  TrackAccumulator(this.sport);
  bool add(TrackPoint point);   // true nếu điểm được chấp nhận
  double get distanceM;
  List<KeptPoint> get kept;
}

class Split { final double fromM, toM; final int movingMs; final double? climbM; }

class TrackSummary {
  factory TrackSummary.of(Iterable<TrackPoint> points, Sport sport);
  final double distanceM, ascentM;
  final List<KeptPoint> kept;
  final List<double?> altitudes;  // cùng độ dài với kept, đã làm mượt
  final List<Split> splits;       // mỗi 1000 m, đoạn cuối có thể ngắn hơn
}
```

- Hàm hỗ trợ test: `List<TrackPoint> northLine({int count, double stepM, int stepS, double Function(int)? altitude, double accuracy = 5, int leg = 0, double fromM = 0, int fromS = 0})`, đi thẳng về bắc từ vĩ độ 21.

- [ ] **Step 1: Viết test bộ lọc**

```dart
test('cộng quãng đường đường thẳng', () {
  final a = run(northLine(count: 101, stepM: 10, stepS: 4));
  expect(a.distanceM, closeTo(1000, 1));
});
test('bỏ điểm sai số trên 25 m', () {
  final a = TrackAccumulator(Sport.run);
  expect(a.add(northLine(count: 1, stepM: 0, stepS: 1, accuracy: 26).single), isFalse);
});
test('bỏ điểm không mới hơn điểm trước', ...);          // cùng time → false
test('bỏ một điểm nhảy 500 m rồi đi tiếp bình thường', ...); // tổng vẫn closeTo(1000, 1)
test('đứng yên rung 2 m trong 10 phút không cộng quãng đường', ...); // distanceM == 0
test('không cộng quãng đường giữa hai chặng', ...);     // leg 0: 500 m, leg 1 cách 300 m: 500 m → 1000
test('điểm đầu sai 5 km không làm mất cả buổi', () {
  final wrong = northLine(count: 1, stepM: 0, stepS: 1, fromM: 5000);
  final real = northLine(count: 101, stepM: 10, stepS: 4, fromS: 2);
  final a = run([...wrong, ...real]);
  expect(a.distanceM, closeTo(1000, 60));   // mất tối đa vài điểm đầu, không cộng 5 km
});
```

- [ ] **Step 2: Chạy** `flutter test test/track` → FAIL vì chưa có lớp

- [ ] **Step 3: Viết `TrackAccumulator`**

Hằng số đặt đầu tệp: sai số 25 m, bước tối thiểu 3 m. So tốc độ với điểm được chấp nhận gần nhất; so 3 m với điểm trong `kept` gần nhất. Khi 5 điểm liên tiếp bị loại vì tốc độ nhưng hợp lý với nhau, neo lại từ điểm thứ 5: tăng `part`, không cộng quãng đường. `part` cũng tăng khi đổi `leg`. `movingMs` là tổng thời gian trong các chặng, không gồm lúc tạm dừng.

- [ ] **Step 4: Viết test số liệu**

```dart
test('đường bằng có nhiễu 2 m không thành leo', ...);    // ascentM == 0
test('lên 100 m rồi xuống 100 m', ...);                  // ascentM closeTo(100, 5)
test('độ cao đổi mốc 30 m giữa buổi không thành leo', () {
  final s = TrackSummary.of(
      northLine(count: 200, stepM: 10, stepS: 4, altitude: (i) => i < 80 ? 40 : 10), Sport.run);
  expect(s.ascentM, 0);
  expect(s.altitudes.first, closeTo(10, 1));   // theo mốc về sau
});
test('không có độ cao', ...);                            // ascentM == 0, altitudes toàn null
test('pace từng km', () {                                // 2500 m, 4 s mỗi 10 m
  expect(s.splits.map((e) => e.toM - e.fromM), [1000, 1000, closeTo(500, 1)]);
  expect(s.splits.first.movingMs, closeTo(400000, 1000));
});
test('không có điểm nào', ...);                          // distanceM == 0, splits rỗng
```

- [ ] **Step 5: Viết `TrackSummary`**

Thứ tự: bỏ `part` chỉ có một điểm; dời mốc độ cao; trung vị 5 điểm; trung bình trong cửa sổ 50 m; tổng leo có ngưỡng 3 m. Dời mốc: hai điểm cách nhau không quá 5 giây mà lệch từ 15 m trở lên thì cộng độ lệch đó vào mọi điểm phía trước. Làm mượt không đi xuyên qua ranh giới `part`. Mốc từng km được nội suy giữa hai điểm.

- [ ] **Step 6: Chạy** `flutter test test/track` → PASS. Commit: `feat(app): lọc GPS và tính số liệu buổi tập`

---

### Task 3: Đọc và ghi GPX

**Files:**
- Create: `app/lib/track/gpx.dart`
- Test: `app/test/track/gpx_test.dart`

**Interfaces:**
- Consumes: `TrackPoint`, `Sport`
- Produces:

```dart
class GpxTrack { final String? name; final Sport? sport; final List<TrackPoint> points; }
enum GpxProblem { tooLarge, unreadable, noTrack, noTime }
class GpxException implements Exception { const GpxException(this.problem); final GpxProblem problem; }
const maxGpxBytes = 20 * 1024 * 1024;
GpxTrack readGpx(Uint8List bytes);
String writeGpx({required String name, required Sport sport, required List<TrackPoint> points});
```

- [ ] **Step 1: Viết test**

```dart
test('ghi rồi đọc lại giữ nguyên dữ liệu', ...); // tọa độ 7 chữ số, độ cao, thời gian UTC, hai leg, tên có dấu và ký tự & <
test('đọc GPX 1.0 và 1.1', ...);
test('đọc tệp có BOM và tiền tố namespace', ...); // <gpx:trkpt>
test('điểm trùng thời gian vẫn đọc được', ...);   // giữ đủ điểm; TrackAccumulator tự bỏ
test('mỗi trkseg là một chặng', ...);             // leg 0, 1
test('báo đúng lỗi', () {
  expect(() => readGpx(utf8Bytes('<gpx')), throwsProblem(GpxProblem.unreadable));
  expect(() => readGpx(utf8Bytes('<gpx/>')), throwsProblem(GpxProblem.noTrack));
  expect(() => readGpx(withoutTime), throwsProblem(GpxProblem.noTime));
  expect(() => readGpx(Uint8List(maxGpxBytes + 1)), throwsProblem(GpxProblem.tooLarge));
});
test('tọa độ ngoài khoảng hợp lệ là tệp hỏng', ...); // lat 91 → unreadable
```

- [ ] **Step 2: Chạy** → FAIL
- [ ] **Step 3: Viết `readGpx`, `writeGpx`**

Tìm thẻ theo tên cục bộ, bỏ qua namespace. Điểm nhập có `accuracy: 0`. Môn đọc từ `<type>` (`running`, `cycling`, `hiking`), không khớp thì `null` và app hỏi người dùng.

- [ ] **Step 4: Chạy** → PASS. Commit: `feat(app): đọc và ghi GPX`

---

### Task 4: Lưu buổi tập

**Files:**
- Create: `app/lib/data/database.dart`, `app/lib/data/activity_store.dart`
- Test: `app/test/data/activity_store_test.dart`

**Interfaces:**
- Consumes: `TrackPoint`, `Sport`, `TrackSummary`, `GpxTrack`
- Produces:

```dart
class Activity {
  final String id; final Sport sport; final String name;
  final DateTime startedAt; final DateTime? endedAt;
  final double distanceM, ascentM; final Duration moving, elapsed; final bool imported;
}
class OpenActivity { final Activity activity; final List<TrackPoint> points; final Duration moving; final int lastLeg; final bool paused; }

class ActivityStore {
  ActivityStore(AppDatabase db);
  Future<String> start(Sport sport, DateTime now);
  Future<void> startLeg(String id, int leg, DateTime now);
  Future<void> endLeg(String id, int leg, DateTime now);
  Future<void> addPoint(String id, TrackPoint point);
  Future<void> finish(String id, DateTime now);
  Future<OpenActivity?> recoverOpen();
  Stream<List<Activity>> watchFinished();         // mới nhất trước
  Future<TrackSummary> summaryOf(String id);
  Future<List<TrackPoint>> pointsOf(String id);
  Future<void> rename(String id, String name);
  Future<void> delete(String id);
  Future<String?> import(GpxTrack track, Sport sport);  // null nếu trùng
}
```

Bảng `activities` và `track_points` theo mục 5 của thiết kế. Thêm bảng `legs` (`activity_id`, `leg`, `started_at`, `ended_at`): giờ chạy phải đúng cả khi GPS chưa bắt được tín hiệu, nên không suy ra từ các điểm.

- [ ] **Step 1: Viết test** với `NativeDatabase.memory()`

```dart
test('kết thúc thì lưu tổng số liệu', ...);       // distanceM closeTo(1000, 1), moving, elapsed
test('tạm dừng tính vào elapsed, không tính vào moving', ...); // 10' chạy, 5' nghỉ, 10' chạy → 20', 25'
test('khôi phục sau khi bị tắt', ...);            // leg mở được đóng tại điểm cuối cùng; paused == true
test('khôi phục khi chưa có điểm nào', ...);      // moving == Duration.zero, không lỗi
test('không mở hai buổi cùng lúc', ...);          // start lần hai ném StateError
test('xóa buổi tập xóa luôn điểm và chặng', ...);
test('nhập trùng trả null', ...);                 // cùng giờ bắt đầu và số điểm
test('nhập lỗi giữa chừng không để lại dữ liệu', ...);
test('tên mặc định theo giờ địa phương', ...);    // 6 giờ → 'Chạy buổi sáng', 19 giờ → 'Chạy buổi tối'
```

- [ ] **Step 2: Chạy** → FAIL
- [ ] **Step 3: Viết bảng và `ActivityStore`**

Chỉ mục duy nhất trên `status` với điều kiện `status <> 'finished'` bảo đảm chỉ có một buổi đang mở. Khóa ngoại xóa theo; bật `PRAGMA foreign_keys`. `finish` và `import` chạy trong giao dịch. Buổi: sáng 4–10, trưa 11–12, chiều 13–17, tối 18–3. Sinh mã: `dart run build_runner build`.

- [ ] **Step 4: Chạy** → PASS. Commit: `feat(app): lưu và khôi phục buổi tập`

---

### Task 5: Điều khiển ghi buổi tập

**Files:**
- Create: `app/lib/recording/location_source.dart`, `app/lib/recording/recording_controller.dart`
- Test: `app/test/recording/recording_controller_test.dart`

**Interfaces:**
- Consumes: `ActivityStore`, `TrackAccumulator`
- Produces:

```dart
enum LocationProblem { serviceOff, denied, deniedForever, approximateOnly }
abstract interface class LocationSource {
  Future<LocationProblem?> prepare();   // null là sẵn sàng
  Stream<TrackPoint> watch(Sport sport);
}

enum RecordingPhase { idle, recording, paused }
enum GpsSignal { searching, good, off }

class RecordingController extends ChangeNotifier {
  RecordingController(ActivityStore store, LocationSource source, {DateTime Function() now});
  RecordingPhase phase; GpsSignal signal; Sport? sport;
  double distanceM; Duration get moving;
  bool get tooShort;                       // dưới 100 m hoặc dưới 1 phút
  Future<LocationProblem?> start(Sport sport);
  Future<void> pause();
  Future<LocationProblem?> resume();
  Future<String> finish();                 // trả id buổi tập
  Future<void> discard();
  Future<bool> restore();                  // true nếu có buổi dang dở, vào trạng thái paused
}
```

- [ ] **Step 1: Viết test** với nguồn GPS giả và đồng hồ giả

```dart
test('điểm được lưu trước khi màn hình cập nhật', ...);
test('thiếu quyền thì không tạo buổi tập', ...);       // start trả denied, phase == idle
test('bấm bắt đầu hai lần chỉ tạo một buổi', ...);
test('điểm đến lúc tạm dừng bị bỏ', ...);
test('10 giây không có điểm thì báo đang tìm', ...);   // signal == searching, moving vẫn tăng
test('tắt GPS giữa buổi rồi bật lại', () async {
  source.fail(const LocationServiceDisabledException());
  expect(controller.signal, GpsSignal.off);
  expect(controller.phase, RecordingPhase.recording);
  source.recover();
  // điểm mới được cộng tiếp vào cùng buổi
});
test('kết thúc khi chưa có điểm nào', ...);            // tooShort == true, finish không lỗi
test('khôi phục giữ quãng đường và mở chặng mới khi tiếp tục', ...);
test('ghi database lỗi thì báo, không mất các điểm trước', ...);
```

- [ ] **Step 2: Chạy** → FAIL
- [ ] **Step 3: Viết controller**

Các điểm được xử lý lần lượt qua một hàng đợi. `pause` và `finish` đợi hàng đợi ghi xong. Khi luồng GPS lỗi, thử `watch` lại mỗi 3 giây trong lúc `phase == recording`.

- [ ] **Step 4: Viết `GeolocatorSource`**

`AndroidSettings(accuracy: best, distanceFilter: 0, intervalDuration: 1 giây, useMSLAltitude: true)` kèm `ForegroundNotificationConfig(notificationTitle: 'Triền đang ghi buổi tập', notificationText: 'Chạm để mở lại', notificationChannelName: 'Ghi buổi tập', enableWakeLock: true, setOngoing: true)`. Manifest thêm `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `POST_NOTIFICATIONS`, `WAKE_LOCK`. Xin quyền thông báo bằng `permission_handler`; bị từ chối vẫn cho ghi.

- [ ] **Step 5: Chạy** `flutter test` → PASS; `flutter build apk --debug` → thành công. Commit: `feat(app): ghi buổi tập bằng GPS`

---

### Task 6: Dải địa hình 3D

**Files:**
- Create: `app/lib/ribbon/ribbon_scene.dart`, `app/lib/ribbon/ribbon_view.dart`
- Test: `app/test/ribbon/ribbon_scene_test.dart`, `app/test/ribbon/ribbon_view_test.dart` và ảnh trong `app/test/ribbon/goldens/`

**Interfaces:**
- Consumes: `TrackSummary`, `TrienColors`
- Produces:

```dart
class RibbonWall { final Offset footA, footB, crestA, crestB; final double level, light, depth; }
class RibbonScene {
  factory RibbonScene.of(TrackSummary summary, {double yaw = 0});
  final List<RibbonWall> walls;          // từ xa đến gần
  final Offset? summit, start; final List<Offset> kmTicks;
}
class RibbonView extends StatefulWidget {
  const RibbonView({required this.summary, required this.sport, this.interactive = false, this.showPlinth = true, this.semanticLabel});
}
```

Tọa độ theo đơn vị bán kính đĩa bằng 1, trục y hướng xuống.

- [ ] **Step 1: Viết test phần tính hình**

```dart
test('tối đa 200 vách', ...);                         // từ 10.000 điểm
test('vẽ từ xa đến gần', ...);                        // depth không tăng
test('đường bằng không thành núi', ...);              // chênh 5 m → cao tối đa 5/30 mức tối đa
test('không có vách nối giữa hai part', ...);
test('mọi điểm nằm trong đĩa ở mọi góc xoay', ...);   // yaw 0, 1, 2, 3
test('buổi không có độ cao vẫn có dải thấp', ...);    // chiều cao > 0, bằng nhau
test('không có điểm hoặc chỉ một chỗ', ...);          // walls rỗng, không NaN
```

- [ ] **Step 2: Chạy** → FAIL
- [ ] **Step 3: Viết `RibbonScene.of`**

Đổi sang mét quanh tâm khung bao; co để điểm xa tâm nhất ở 0,78. Xoay `yaw`, rồi chiếu `(x, -0.42·y - h)`. Cao nhất 0,62, tương ứng biên độ `max(30, max-min)`. `level` theo smoothstep; `light` là tích vô hướng giữa pháp tuyến vách và hướng nắng phía trên bên phải, trong khoảng -1 đến 1.

- [ ] **Step 4: Viết `RibbonView`**

Đĩa, vòng chấm, 72 vạch, bóng xanh, chuyển màu, viền sáng và vạch km theo mục 4 của `DESIGN.md`. Kéo ngang để xoay. Chỉ tính lại `RibbonScene` khi `summary` hoặc `yaw` đổi; đĩa và dải ở hai `RepaintBoundary`. Không có đường đi thì hiện đĩa trống và "Chưa có đường chạy".

- [ ] **Step 5: Test giao diện và ảnh chuẩn**

```dart
testWidgets('kéo ngang làm đổi góc xoay', ...);
testWidgets('có nhãn cho trình đọc màn hình', ...);
testWidgets('ảnh chuẩn sáng, tối, trống', ...);  // matchesGoldenFile, chỉ chạy trên Windows
```

Tạo ảnh bằng `flutter test --update-goldens test/ribbon`, **mở ảnh ra xem** và so với mẫu `https://stringers.io/styles/refs/ribbon-relief.jpg` trước khi nhận.

- [ ] **Step 6: Chạy** → PASS. Commit: `feat(app): dải địa hình 3D`

---

### Task 7: Màn hình ghi và thanh điều hướng

**Files:**
- Create: `app/lib/app/shell.dart`, `app/lib/screens/record_screen.dart`
- Modify: `app/lib/main.dart`
- Test: `app/test/screens/record_screen_test.dart`, `app/test/app/shell_test.dart`

**Interfaces:**
- Consumes: `RecordingController`, `ActivityStore`, `ThemeController`
- Produces: `class AppScope extends InheritedWidget { final ActivityStore store; final RecordingController recording; final ThemeController theme; static AppScope of(BuildContext); }`, `class Shell extends StatefulWidget`, `Future<void> openRecorder(BuildContext)`

- [ ] **Step 1: Viết test**

```dart
testWidgets('chọn môn rồi bắt đầu', ...);
testWidgets('từ chối quyền hẳn thì có nút mở cài đặt', ...);
testWidgets('chạm nhanh nút kết thúc không kết thúc, giữ 1 giây thì có', ...);
testWidgets('buổi quá ngắn hỏi Lưu hoặc Bỏ', ...);        // gồm trường hợp 0 điểm
testWidgets('mở app có buổi dang dở', ...);               // Tiếp tục, Kết thúc và lưu, Xóa
testWidgets('nút quay lại khi đang ghi không dừng việc ghi', ...);
testWidgets('chữ phóng to 1.3 không tràn ở màn 360x640', ...);
```

- [ ] **Step 2: Chạy** → FAIL
- [ ] **Step 3: Viết giao diện**

Thanh nổi cao 66: `Hôm nay`, `Nhật ký`, nút tròn 58, `Tháng`, `Dữ liệu`. Nút tròn mở màn hình ghi; đang ghi thì hiện thời gian chạy. Trình đọc màn hình không giữ nút được, nên nút kết thúc có thêm hành động ngữ nghĩa kèm hộp xác nhận. **Xóa** buổi dang dở cũng cần xác nhận.

- [ ] **Step 4: Chạy** → PASS. Commit: `feat(app): màn hình ghi và điều hướng`

---

### Task 8: Hôm nay, Nhật ký và Chi tiết

**Files:**
- Create: `app/lib/screens/today_screen.dart`, `logbook_screen.dart`, `detail_screen.dart`, `app/lib/widgets/profile_chart.dart`, `app/lib/widgets/activity_row.dart`
- Test: `app/test/screens/today_screen_test.dart`, `logbook_screen_test.dart`, `detail_screen_test.dart`

**Interfaces:**
- Consumes: `AppScope`, `RibbonView`, `TrackSummary`, `writeGpx`, hàm định dạng
- Produces: `class ProfileChart extends StatelessWidget { const ProfileChart({required TrackSummary summary, required Sport sport}); }`, `class DetailScreen extends StatelessWidget { const DetailScreen({required String activityId}); }`

- [ ] **Step 1: Viết test**

```dart
testWidgets('Hôm nay hiện buổi gần nhất và tổng tuần', ...); // tuần bắt đầu thứ Hai
testWidgets('chưa có buổi nào thì mời bắt đầu', ...);
testWidgets('Nhật ký xếp mới nhất trước, chạm mở chi tiết', ...);
testWidgets('dải 7 ngày tính theo ngày địa phương', ...);    // buổi 23:50 thuộc ngày bắt đầu
testWidgets('Chi tiết có bốn số liệu và pace từng km', ...);
testWidgets('đổi tên: bỏ khoảng trắng thừa, không cho trống, tối đa 60 ký tự', ...);
testWidgets('xóa phải xác nhận rồi quay về', ...);
testWidgets('xuất GPX gọi chia sẻ với tệp .gpx', ...);       // hàm chia sẻ truyền vào được
testWidgets('đọc dữ liệu lỗi thì có nút thử lại', ...);
```

- [ ] **Step 2: Chạy** → FAIL
- [ ] **Step 3: Viết ba màn hình**

Bố cục theo mục 5 và 6 của `DESIGN.md`. Đạp xe hiện km/h thay cho pace. Dải nhỏ trong Nhật ký được tính ngoài luồng giao diện bằng `Isolate.run` và nhớ lại theo `id`. Km chậm nhất dùng màu cam đỏ. Nút chính của Chi tiết là `Xuất GPX`.

- [ ] **Step 4: Chạy** → PASS. Commit: `feat(app): hôm nay, nhật ký và chi tiết`

---

### Task 9: Tháng và Dữ liệu

**Files:**
- Create: `app/lib/month/month_scene.dart`, `app/lib/month/month_view.dart`, `app/lib/screens/month_screen.dart`, `app/lib/screens/data_screen.dart`
- Test: `app/test/month/month_scene_test.dart`, `app/test/screens/month_screen_test.dart`, `app/test/screens/data_screen_test.dart`

**Interfaces:**
- Consumes: `Activity`, `ActivityStore.import`, `readGpx`, `ThemeController`
- Produces:

```dart
class DayBlock { final DateTime day; final bool inMonth; final double distanceM; final Sport? sport; final double height; }
class MonthScene {
  factory MonthScene.of(DateTime month, List<Activity> activities);
  final List<List<DayBlock>> weeks;   // 4 đến 6 tuần, bắt đầu thứ Hai
  final DayBlock? longest;
  final double distanceM, ascentM; final Duration moving; final Map<Sport, double> bySport;
}
```

- [ ] **Step 1: Viết test**

```dart
test('tháng 2/2027 có 4 tuần, tháng 8/2027 có 6 tuần', ...);
test('ngày có hai môn lấy màu môn dài hơn, cao theo tổng', ...);
test('ngày dài nhất cao 1, ngày nghỉ cao 0', ...);
testWidgets('chuyển tháng, không đi quá tháng hiện tại', ...);
testWidgets('nhập GPX thành công, trùng, và từng loại lỗi có câu riêng', ...);
testWidgets('tệp không ghi môn thì hỏi môn', ...);
testWidgets('đổi sáng tối được nhớ lại', ...);
```

- [ ] **Step 2: Chạy** → FAIL
- [ ] **Step 3: Viết phần tính hình và hai màn hình**

Cột đẳng trục vẽ từ sau ra trước, dùng cùng hướng nắng với dải 3D. Chọn tệp bằng `file_selector`; đọc GPX trong `Isolate.run`. Kiểm tra dung lượng trước khi đọc tệp.

- [ ] **Step 4: Chạy** → PASS. Commit: `feat(app): thống kê tháng và nhập GPX`

---

### Task 10: Thử trên máy ảo và hoàn thiện

**Files:**
- Create: `app/integration_test/recording_test.dart`, `app/tool/replay_gpx.dart`, `app/tool/sample_ridge.gpx`, `README.md`, `docs/images/`

**Interfaces:**
- `dart run tool/replay_gpx.dart <tệp.gpx> [tốc độ]` gửi từng điểm bằng `adb emu geo fix <lng> <lat> <độ cao>`.

- [ ] **Step 1: Tuyến mẫu**

Sinh `sample_ridge.gpx` bằng công thức: vòng khép kín khoảng 5 km, chênh 180 m, 1 điểm mỗi giây. Không dùng đường chạy thật của ai.

- [ ] **Step 2: Test tích hợp**

Ghi với GPS giả, tạm dừng, tiếp tục, kết thúc, xem ở Nhật ký, xuất rồi nhập lại báo trùng. Run: `flutter test integration_test` → PASS.

- [ ] **Step 3: Thử tay trên máy ảo `Medium_Phone`**

| Việc | Đạt khi |
|---|---|
| Phát tuyến mẫu, tắt màn hình 3 phút | Các điểm trong lúc tắt màn hình vẫn có trong database |
| `adb shell am force-stop com.trien.app` khi đang ghi | Mở lại thấy hộp khôi phục, mất tối đa một điểm |
| Tắt vị trí rồi bật lại | Màn hình báo, sau đó ghi tiếp |
| Xoay dải 3D ở bản profile | Khung hình trung bình dưới 16 ms; máy ảo chỉ cho số tham khảo |
| Chụp mọi màn hình sáng và tối | Xem từng ảnh, so với `DESIGN.md`, sửa lỗi rồi chụp lại |

- [ ] **Step 4: README**

Gồm: ảnh màn hình, cách chạy, sơ đồ luồng dữ liệu, cách lọc GPS, giới hạn khi vuốt tắt app, nguồn tham khảo giao diện (Stringers, Ribbon Relief), phần chưa thử trên điện thoại thật.

- [ ] **Step 5: Kiểm tra cuối và commit**

Run: `flutter analyze`, `flutter test`, `flutter build apk --release` → đều thành công. Bản release ký bằng khóa debug, chỉ để cài thử.
Commit: `docs: README và kiểm thử trên máy ảo`
