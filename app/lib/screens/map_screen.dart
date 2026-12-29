import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/options.dart';
import '../app/theme.dart';
import '../widgets/controls.dart';
import '../widgets/track_map.dart';

/// Bản đồ toàn màn hình, kéo và phóng to được.
class MapScreen extends StatelessWidget {
  const MapScreen(this.content, {super.key});

  final MapContent content;

  static Route<void> route(MapContent content) =>
      MaterialPageRoute(builder: (_) => MapScreen(content));

  @override
  Widget build(BuildContext context) {
    final options = AppScope.of(context).options;
    return Scaffold(
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
              child: Row(
                children: [
                  RoundButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Quay lại',
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      content.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TrienText.rowTitle.copyWith(
                        color: TrienColors.of(context).ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ListenableBuilder(
                    listenable: options,
                    builder: (context, _) {
                      final terrain = options[Option.terrain];
                      return RoundButton(
                        icon: terrain
                            ? Icons.map_rounded
                            : Icons.terrain_rounded,
                        tooltip: terrain ? 'Xem đường phố' : 'Xem địa hình',
                        onPressed: () =>
                            options.set(Option.terrain, on: !terrain),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: SafeArea(top: false, child: TrackMap(content))),
        ],
      ),
    );
  }
}
