import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart' hide Split;
import 'package:share_plus/share_plus.dart';

import '../app/app_scope.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../ribbon/ribbon_view.dart';
import '../track/gpx.dart';
import '../track/track_accumulator.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';
import '../widgets/controls.dart';
import '../widgets/figure.dart';
import '../widgets/loaded.dart';
import '../widgets/profile_chart.dart';
import '../widgets/sky.dart';
import '../widgets/sport.dart';

typedef ShareFile = Future<void> Function(String name, String contents);

/// Mở bảng chia sẻ của Android với một tệp.
Future<void> shareFile(String name, String contents) =>
    SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(contents),
            mimeType: 'application/gpx+xml',
          ),
        ],
        fileNameOverrides: [name],
      ),
    );

String ribbonLabel(Activity activity) =>
    'Dải địa hình ${activity.name}, dài ${formatKm(activity.distanceM)} km, '
    'leo ${formatMetres(activity.ascentM)} mét';

const maxNameLength = 60;

class DetailScreen extends StatelessWidget {
  const DetailScreen({
    required this.activityId,
    this.share = shareFile,
    super.key,
  });

  final String activityId;
  final ShareFile share;

  static Route<void> route(String activityId) =>
      MaterialPageRoute(builder: (_) => DetailScreen(activityId: activityId));

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    return Loaded(
      source: store.watchFinished,
      builder: (context, activities) {
        final activity = activities
            .where((activity) => activity.id == activityId)
            .firstOrNull;
        // Vừa bị xóa, màn hình đang đóng.
        if (activity == null) return const Scaffold();
        return _Detail(activity: activity, share: share);
      },
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.activity, required this.share});

  final Activity activity;
  final ShareFile share;

  Future<void> _export(BuildContext context) async {
    try {
      final points = await AppScope.of(context).store.pointsOf(activity.id);
      final safe = activity.name
          .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '-')
          .characters
          .take(maxNameLength);
      await share(
        '$safe.gpx',
        writeGpx(
          name: activity.name,
          sport: activity.sport,
          // GPX không ghi sai số, nên điểm xấu mà xuất ra thì nhập lại sẽ
          // được tin như điểm tốt.
          points: [
            for (final point in points)
              if (point.accuracy <= maxAccuracyM) point,
          ],
        ),
      );
    } on Object {
      if (context.mounted) tell(context, 'Chưa xuất được. Bạn thử lại nhé.');
    }
  }

  Future<void> _rename(BuildContext context) async {
    final store = AppScope.of(context).store;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: activity.name),
    );
    if (name == null) return;
    try {
      await store.rename(activity.id, name);
    } on Object {
      if (context.mounted) tell(context, 'Chưa đổi được tên. Bạn thử lại nhé.');
    }
  }

  Future<void> _delete(BuildContext context) async {
    final store = AppScope.of(context).store;
    final navigator = Navigator.of(context);
    final yes = await ask(
      context,
      title: 'Xóa buổi tập này?',
      message: 'Đường chạy và số liệu sẽ mất hẳn, không lấy lại được.',
      yes: 'Xóa buổi tập',
      no: 'Giữ lại',
      danger: true,
    );
    if (yes != true) return;
    try {
      await store.delete(activity.id);
      if (navigator.mounted) navigator.pop();
    } on Object {
      if (context.mounted) tell(context, 'Chưa xóa được. Bạn thử lại nhé.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final store = AppScope.of(context).store;
    return Scaffold(
      body: Sky(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _header(context),
              Expanded(
                child: Loaded<TrackSummary>(
                  source: () => Stream.fromFuture(store.summaryOf(activity.id)),
                  builder: _body,
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: ColoredBox(
        color: colors.canvas,
        child: SafeArea(
          minimum: const EdgeInsets.only(bottom: 16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
            child: PrimaryButton(
              label: 'Xuất GPX',
              icon: Icons.ios_share_rounded,
              onPressed: activity.distanceM > 0 ? () => _export(context) : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final colors = TrienColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
      child: Row(
        children: [
          RoundButton(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Quay lại',
            onPressed: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              children: [
                Text(
                  '${activity.sport.label} · '
                          '${formatWhen(activity.startedAt, AppScope.of(context).now())}'
                      .toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TrienText.legend.copyWith(
                    color: colors.secondary,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  activity.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TrienText.rowTitle.copyWith(color: colors.ink),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<Future<void> Function(BuildContext)>(
            tooltip: 'Tùy chọn',
            color: colors.surface,
            onSelected: (action) => action(context),
            icon: Icon(Icons.more_horiz_rounded, size: 22, color: colors.ink),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(48),
              backgroundColor: colors.surface,
            ),
            itemBuilder: (_) => [
              PopupMenuItem(value: _rename, child: const Text('Đổi tên')),
              PopupMenuItem(value: _delete, child: const Text('Xóa')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, TrackSummary summary) {
    final colors = TrienColors.of(context);
    final heights = summary.altitudes.nonNulls;
    final Activity(:sport, :moving, :distanceM) = activity;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          sliver: SliverList.list(
            children: [
              SizedBox(
                height: 272,
                child: RibbonView(
                  summary: summary,
                  sport: sport,
                  interactive: true,
                  semanticLabel: ribbonLabel(activity),
                ),
              ),
              const SizedBox(height: 10),
              Panel(
                radius: TrienRadius.strip,
                child: Row(
                  spacing: 10,
                  children: [
                    for (final (value, unit, legend) in [
                      (formatKm(distanceM), 'km', 'QUÃNG ĐƯỜNG'),
                      (formatMetres(activity.ascentM), 'm', 'LEO'),
                      (formatDuration(moving), null, 'THỜI GIAN'),
                      (
                        formatEffort(sport, moving, distanceM),
                        null,
                        effortUnit(sport).toUpperCase(),
                      ),
                    ])
                      Expanded(
                        child: MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Figure(
                                value,
                                unit: unit,
                                style: TrienText.outingName,
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  legend,
                                  style: TrienText.legend.copyWith(
                                    color: colors.secondary,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: TrienSpace.cardGap),
              if (summary.kept.isNotEmpty)
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Text(
                            'ĐỘ CAO',
                            style: TrienText.legend.copyWith(
                              color: colors.secondary,
                            ),
                          ),
                          if (heights.isNotEmpty)
                            Text(
                              '${formatMetres(heights.reduce(min))} – '
                              '${formatMetres(heights.reduce(max))} m',
                              style: TrienText.dataMono.copyWith(
                                color: colors.secondary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ProfileChart(summary: summary, sport: sport),
                      if (summary.splits.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _Splits(splits: summary.splits, sport: sport),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Từng km: thanh càng dài là càng nhanh, km chậm nhất có màu.
class _Splits extends StatelessWidget {
  const _Splits({required this.splits, required this.sport});

  final List<Split> splits;
  final Sport sport;

  static double _speed(Split split) =>
      (split.toM - split.fromM) / max(1, split.movingMs);

  static String _km(double metres) =>
      formatKm(metres, decimals: metres % 1000 == 0 ? 0 : 1);

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final speeds = splits.map(_speed).toList();
    final fastest = speeds.reduce(max);
    final slowest = speeds.reduce(min);
    final (low, high) = colors.ramp(sport);
    final mono = TrienText.dataMono.copyWith(color: colors.secondary);
    return Column(
      children: [
        for (final (index, split) in splits.indexed)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: () {
                final hardest =
                    fastest > slowest && index == speeds.indexOf(slowest);
                final climb = split.climbM?.round();
                return Row(
                  children: [
                    SizedBox(
                      width: scaler.scale(58),
                      child: Text(
                        '${_km(split.fromM)}–${_km(split.toM)}',
                        style: mono,
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: 7,
                        alignment: Alignment.centerLeft,
                        decoration: ShapeDecoration(
                          color: colors.well,
                          shape: const StadiumBorder(),
                        ),
                        child: FractionallySizedBox(
                          widthFactor: speeds[index] / fastest,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              shape: const StadiumBorder(),
                              gradient: LinearGradient(
                                colors: hardest
                                    ? [low, high]
                                    : [colors.ink, colors.ink],
                              ),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: scaler.scale(50),
                      child: Text(
                        formatEffort(
                          sport,
                          Duration(milliseconds: split.movingMs),
                          split.toM - split.fromM,
                        ),
                        textAlign: TextAlign.end,
                        style: TrienText.metric.copyWith(
                          color: colors.ink,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: scaler.scale(56),
                      child: Text(
                        climb == null
                            ? '–'
                            : '${climb > 0
                                  ? '+'
                                  : climb < 0
                                  ? '−'
                                  : ''}${climb.abs()} m',
                        textAlign: TextAlign.end,
                        style: hardest ? mono.copyWith(color: high) : mono,
                      ),
                    ),
                  ],
                );
              }(),
            ),
          ),
      ],
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _text = TextEditingController(text: widget.name);

  String get _name => _text.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  void _save() {
    if (_name.isNotEmpty) Navigator.pop(context, _name);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: TrienColors.of(context).surface,
    scrollable: true,
    title: const Text('Đổi tên', style: TrienText.outingName),
    content: TextField(
      controller: _text,
      autofocus: true,
      maxLength: maxNameLength,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: 'Tên buổi tập'),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      ListenableBuilder(
        listenable: _text,
        builder: (context, _) => TextButton(
          onPressed: _name.isEmpty ? null : _save,
          child: const Text('Lưu tên'),
        ),
      ),
    ],
  );
}
