import 'dart:math';
import 'dart:ui';

import '../track/track_accumulator.dart';
import '../track/track_summary.dart';

/// Độ nghiêng của đĩa khi nhìn từ trên xuống.
const ribbonPitch = 0.42;
const maxRibbonHeight = 0.62;

/// Chỗ thấp nhất vẫn đủ cao để thấy là một dải.
const _baseHeight = 0.12;
const _maxWalls = 200;
const _trackRadius = 0.78;

/// Địa hình chênh ít hơn mức này không được phóng thành núi.
const _minReliefM = 30.0;

/// 0 là tròn đều, 1 là thẳng tắp; trên mức này coi là đường dài và hẹp.
const _longTrack = 0.7;
const _longTrackTilt = 0.3;

/// Hướng nắng trên mặt đất: từ phía sau bên phải.
const _sunX = 0.94;
const _sunY = 0.34;

class RibbonWall {
  const RibbonWall({
    required this.footA,
    required this.footB,
    required this.crestA,
    required this.crestB,
    required this.level,
    required this.light,
    required this.depth,
    required this.kmTick,
  });

  final Offset footA;
  final Offset footB;
  final Offset crestA;
  final Offset crestB;

  /// 0 là chỗ thấp nhất, 1 là đỉnh.
  final double level;

  /// 1 là mặt hướng thẳng vào nắng, -1 là khuất nắng.
  final double light;

  /// Càng lớn càng xa người xem.
  final double depth;

  /// Buổi tập đi qua một mốc km trong vách này.
  final bool kmTick;
}

class RibbonMark {
  const RibbonMark({
    required this.foot,
    required this.crest,
    required this.altitude,
    required this.distanceM,
  });

  final Offset foot;
  final Offset crest;
  final double? altitude;
  final double distanceM;
}

/// Hình của dải địa hình, tính theo bán kính đĩa bằng 1, trục y hướng xuống.
class RibbonScene {
  const RibbonScene._({
    required this.walls,
    this.yaw = 0,
    this.summit,
    this.start,
  });

  /// [yaw] tính từ góc nhìn có vùng cao ở phía sau, để núi không che đường.
  factory RibbonScene.of(TrackSummary summary, {double yaw = 0}) {
    final parts = _resample(summary);
    if (parts.isEmpty) return const RibbonScene._(walls: []);

    final all = parts.expand((part) => part).toList();
    final altitudes = all.map((node) => node.altitude).nonNulls;
    final low = altitudes.isEmpty ? 0.0 : altitudes.reduce(min);
    final high = altitudes.isEmpty ? 0.0 : altitudes.reduce(max);
    final relief = max(_minReliefM, high - low);
    double level(_Node node) => ((node.altitude ?? low) - low) / relief;

    final west = all.map((node) => node.x).reduce(min);
    final east = all.map((node) => node.x).reduce(max);
    final south = all.map((node) => node.y).reduce(min);
    final north = all.map((node) => node.y).reduce(max);
    final midX = (west + east) / 2;
    final midY = (south + north) / 2;
    final reach = all
        .map((n) => sqrt(pow(n.x - midX, 2) + pow(n.y - midY, 2)))
        .reduce(max);
    final scale = _trackRadius / reach;
    var highX = 0.0;
    var highY = 0.0;
    var spreadX = 0.0;
    var spreadY = 0.0;
    var spreadXY = 0.0;
    for (final node in all) {
      final (x, y) = (node.x - midX, node.y - midY);
      highX += x * level(node);
      highY += y * level(node);
      spreadX += x * x;
      spreadY += y * y;
      spreadXY += x * y;
    }
    final skew = sqrt(pow(spreadX - spreadY, 2) + 4 * spreadXY * spreadXY);
    var facing = yaw;
    if (skew > _longTrack * (spreadX + spreadY)) {
      // Đường dài và hẹp: đặt nằm ngang, nhìn dọc thì chỉ thấy một vạch.
      facing += _longTrackTilt - atan2(2 * spreadXY, spreadX - spreadY) / 2;
      final turn = facing - yaw;
      if (highX * sin(turn) + highY * cos(turn) < 0) facing += pi;
    } else if (highX != 0 || highY != 0) {
      facing += pi / 2 - atan2(highY, highX);
    }
    final (sine, cosine) = (sin(facing), cos(facing));

    /// Vị trí trên mặt đĩa sau khi xoay; y dương là phía xa.
    Offset ground(_Node node) {
      final x = (node.x - midX) * scale;
      final y = (node.y - midY) * scale;
      return Offset(x * cosine - y * sine, x * sine + y * cosine);
    }

    Offset foot(Offset ground) => Offset(ground.dx, -ribbonPitch * ground.dy);
    Offset crest(_Node node, Offset ground) =>
        foot(ground) -
        Offset(0, _baseHeight + (maxRibbonHeight - _baseHeight) * level(node));
    RibbonMark mark(_Node node) => RibbonMark(
      foot: foot(ground(node)),
      crest: crest(node, ground(node)),
      altitude: node.altitude,
      distanceM: node.distanceM,
    );

    final walls = <RibbonWall>[];
    for (final part in parts) {
      for (var i = 1; i < part.length; i++) {
        final (a, b) = (part[i - 1], part[i]);
        final (groundA, groundB) = (ground(a), ground(b));
        final along = groundB - groundA;
        // Pháp tuyến của mặt quay về phía người xem.
        var normal = Offset(along.dy, -along.dx);
        if (normal.dy > 0) normal = -normal;
        final length = normal.distance;
        walls.add(
          RibbonWall(
            footA: foot(groundA),
            footB: foot(groundB),
            crestA: crest(a, groundA),
            crestB: crest(b, groundB),
            level: _smoothstep((level(a) + level(b)) / 2),
            light: length == 0
                ? 0
                : (normal.dx * _sunX + normal.dy * _sunY) / length,
            depth: (groundA.dy + groundB.dy) / 2,
            kmTick: b.distanceM ~/ 1000 > a.distanceM ~/ 1000,
          ),
        );
      }
    }
    walls.sort((a, b) => b.depth.compareTo(a.depth));

    final measured = all.where((node) => node.altitude != null);
    return RibbonScene._(
      walls: walls,
      yaw: facing,
      start: mark(all.first),
      summit: measured.isEmpty
          ? null
          : mark(measured.reduce((a, b) => b.altitude! > a.altitude! ? b : a)),
    );
  }

  /// Xếp từ xa đến gần, vẽ theo thứ tự này thì vách gần che vách xa.
  final List<RibbonWall> walls;

  /// Góc đã xoay so với hướng bắc ở phía xa.
  final double yaw;

  /// Trống khi buổi tập không có độ cao.
  final RibbonMark? summit;
  final RibbonMark? start;
}

class _Node {
  const _Node(this.x, this.y, this.altitude, this.distanceM);

  /// Mét về phía đông và phía bắc của điểm đầu.
  final double x;
  final double y;
  final double? altitude;
  final double distanceM;
}

/// Rút mỗi đoạn liền mạch thành các nút cách đều, tổng cộng tối đa
/// [_maxWalls] vách.
List<List<_Node>> _resample(TrackSummary summary) {
  final parts = <int, List<_Node>>{};
  final origin = summary.kept.firstOrNull?.point;
  if (origin == null) return const [];
  const metresPerDegree = 111194.9266;
  final metresPerLng = metresPerDegree * cos(origin.lat * pi / 180);
  for (var i = 0; i < summary.kept.length; i++) {
    final KeptPoint(:point, :distanceM, :part) = summary.kept[i];
    (parts[part] ??= []).add(
      _Node(
        // Đi qua kinh tuyến 180 vẫn là một bước ngắn.
        ((point.lng - origin.lng + 540) % 360 - 180) * metresPerLng,
        (point.lat - origin.lat) * metresPerDegree,
        summary.altitudes[i],
        distanceM,
      ),
    );
  }

  double length(List<_Node> part) => part.last.distanceM - part.first.distanceM;
  final longest = parts.values.where((part) => length(part) > 0).toList()
    ..sort((a, b) => length(b).compareTo(length(a)));
  final drawn = longest.take(_maxWalls ~/ 2).toList();
  if (drawn.isEmpty) return const [];
  drawn.sort((a, b) => a.first.distanceM.compareTo(b.first.distanceM));

  final total = drawn.map(length).reduce((a, b) => a + b);
  final spare = _maxWalls - drawn.length;
  return [
    for (final part in drawn)
      _evenly(part, 1 + (spare * length(part) / total).floor()),
  ];
}

List<_Node> _evenly(List<_Node> part, int walls) {
  final from = part.first.distanceM;
  final step = (part.last.distanceM - from) / walls;
  var next = 1;
  return [
    for (var i = 0; i <= walls; i++)
      () {
        final target = i == walls ? part.last.distanceM : from + i * step;
        while (next < part.length - 1 && part[next].distanceM < target) {
          next++;
        }
        final (a, b) = (part[next - 1], part[next]);
        final t = (target - a.distanceM) / (b.distanceM - a.distanceM);
        final (low, high) = (a.altitude, b.altitude);
        return _Node(
          a.x + (b.x - a.x) * t,
          a.y + (b.y - a.y) * t,
          low == null || high == null ? low ?? high : low + (high - low) * t,
          target,
        );
      }(),
  ];
}

double _smoothstep(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}
