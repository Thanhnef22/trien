import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app/app_scope.dart';
import '../app/options.dart';
import '../app/theme.dart';
import '../screens/map_screen.dart';
import '../track/track_summary.dart';
import 'controls.dart';

/// Ảnh bản đồ của OpenGIS.VN; `{r}` lấy bản nét cho màn hình dày điểm ảnh.
/// Đổi nhà cung cấp thì đổi cả phần ghi nguồn bên dưới.
const _streets = 'https://maps.opengis.vn/raster/main/{z}/{x}/{y}{r}.webp';
const _dark = 'https://maps.opengis.vn/raster/osm-dark/{z}/{x}/{y}{r}.webp';
const _terrain = 'https://maps.opengis.vn/raster/terrain/{z}/{x}/{y}{r}.png';
const _credit = '© OpenGIS.VN · © OpenStreetMap contributors';

/// Phần ghi nguồn OpenGIS.VN yêu cầu, quá dài để để hết trên bản đồ.
const _fullCredit =
    '© OpenStreetMap contributors (ODbL), openstreetmap.org/copyright\n'
    'Nền thế giới: Protomaps\n'
    'Địa hình: USGS SRTM\n'
    'Hành chính: thanglequoc (MIT), HuyChuong (CC BY 4.0)\n'
    'Đảo: Wikipedia (CC BY-SA 4.0)\n'
    'Bản đồ do OpenGIS.VN (maps.opengis.vn) cung cấp, chỉ để tham khảo.';

/// Những thứ vẽ trên bản đồ.
class MapContent {
  const MapContent({
    required this.title,
    this.lines = const [],
    this.color = Colors.black,
    this.pins = const [],
    this.here,
  });

  /// Mỗi phần liền mạch của đường chạy là một nét, để chỗ tạm dừng bị hở.
  factory MapContent.track(
    String title,
    TrackSummary summary, {
    required Color color,
  }) {
    final lines = <int, List<LatLng>>{};
    for (final kept in summary.kept) {
      (lines[kept.part] ??= []).add(LatLng(kept.point.lat, kept.point.lng));
    }
    return MapContent(title: title, lines: [...lines.values], color: color);
  }

  final String title;
  final List<List<LatLng>> lines;
  final Color color;
  final List<({String name, LatLng at, VoidCallback onTap})> pins;

  /// Chỗ người dùng đang đứng.
  final LatLng? here;

  List<LatLng> get _all => [
    ...lines.expand((line) => line),
    for (final pin in pins) pin.at,
    ?here,
  ];
}

/// Bản đồ có ghi nguồn, theo điều khoản của OpenGIS.VN và OpenStreetMap. Không
/// tải được ảnh thì báo, và vẫn thấy đường chạy trên nền trơn.
class TrackMap extends StatelessWidget {
  const TrackMap(this.content, {this.interactive = true, super.key});

  final MapContent content;
  final bool interactive;

  Future<void> _showCredit(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Nguồn bản đồ'),
      content: const Text(_fullCredit),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final options = AppScope.of(context).options;
    return ListenableBuilder(
      listenable: options,
      builder: (context, _) {
        final url = options[Option.terrain]
            ? _terrain
            : Theme.of(context).brightness == Brightness.dark
            ? _dark
            : _streets;
        return FlutterMap(
          options: MapOptions(
            initialCameraFit: CameraFit.coordinates(
              coordinates: content._all,
              padding: const EdgeInsets.all(36),
              maxZoom: 16,
            ),
            maxZoom: 19,
            backgroundColor: colors.well,
            interactionOptions: InteractionOptions(
              flags: interactive
                  ? InteractiveFlag.all & ~InteractiveFlag.rotate
                  : InteractiveFlag.none,
            ),
          ),
          children: [
            // Đổi kiểu thì bỏ ảnh cũ, không để hai kiểu lẫn nhau.
            _Tiles(url, key: ValueKey(url)),
            if (content.lines.isNotEmpty)
              PolylineLayer(
                polylines: [
                  for (final line in content.lines)
                    Polyline(
                      points: line,
                      strokeWidth: 5,
                      color: content.color,
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (content.lines.isNotEmpty) ...[
                  _dot(content.lines.last.last, Colors.black),
                  _dot(content.lines.first.first, Colors.white),
                ],
                if (content.here case final here?)
                  _dot(here, TrienColors.light.rideHigh),
                for (final pin in content.pins)
                  Marker(
                    point: pin.at,
                    width: 48,
                    height: 48,
                    alignment: Alignment.topCenter,
                    child: IconButton(
                      tooltip: pin.name,
                      onPressed: interactive ? pin.onTap : null,
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.location_on,
                        size: 44,
                        color: TrienColors.light.runHigh,
                        shadows: const [
                          Shadow(color: Colors.white, blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            Align(
              alignment: Alignment.bottomRight,
              child: Semantics(
                button: interactive,
                child: GestureDetector(
                  onTap: interactive ? () => _showCredit(context) : null,
                  child: ColoredBox(
                    color: colors.surface.withValues(alpha: 0.85),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Text(
                        _credit,
                        style: TrienText.caption.copyWith(
                          color: colors.ink,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static Marker _dot(LatLng at, Color color) => Marker(
    point: at,
    width: 16,
    height: 16,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(
          width: 3,
          color: color == Colors.white ? Colors.black : Colors.white,
        ),
      ),
    ),
  );
}

/// Bản đồ nhỏ đứng yên trong một màn hình, chạm để mở lớn. Chưa được đồng ý thì
/// chỉ có lời giải thích và nút bật.
class MapPanel extends StatelessWidget {
  const MapPanel(this.content, {super.key});

  final MapContent content;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final options = AppScope.of(context).options;
    return ListenableBuilder(
      listenable: options,
      builder: (context, _) => options[Option.map]
          ? Semantics(
              button: true,
              label: 'Mở bản đồ lớn',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.push(context, MapScreen.route(content)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(TrienRadius.card),
                  child: SizedBox(
                    height: 220,
                    child: IgnorePointer(
                      child: TrackMap(content, interactive: false),
                    ),
                  ),
                ),
              ),
            )
          : Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Ảnh bản đồ tải từ OpenGIS.VN, nên máy chủ của họ sẽ biết '
                    'khu vực bạn xem.',
                    style: TrienText.caption.copyWith(
                      color: colors.secondary,
                      fontSize: 14,
                    ),
                  ),
                  QuietButton(
                    label: 'Xem bản đồ',
                    onPressed: () => options.set(Option.map, on: true),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Tiles extends StatefulWidget {
  const _Tiles(this.url, {super.key});

  final String url;

  @override
  State<_Tiles> createState() => _TilesState();
}

class _TilesState extends State<_Tiles> {
  late final TileProvider _provider = AppScope.of(context).mapTiles();
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        TileLayer(
          urlTemplate: widget.url,
          retinaMode: RetinaMode.isHighDensity(context),
          userAgentPackageName: 'com.trien.app',
          tileProvider: _provider,
          errorTileCallback: (_, _, _) {
            if (mounted && !_failed) setState(() => _failed = true);
          },
        ),
        if (_failed)
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(TrienRadius.flag),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Text(
                    'Chưa tải được ảnh bản đồ',
                    style: TrienText.caption.copyWith(color: colors.ink),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
