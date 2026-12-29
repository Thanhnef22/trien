import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart' hide Split;
import 'package:share_plus/share_plus.dart';

import '../app/app_scope.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../data/database.dart';
import '../ribbon/ribbon_view.dart';
import '../track/gpx.dart';
import '../track/track_accumulator.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';
import '../widgets/controls.dart';
import '../widgets/figure.dart';
import '../widgets/loaded.dart';
import '../widgets/profile_chart.dart';
import '../widgets/ranking_panel.dart';
import '../widgets/sky.dart';
import '../widgets/sport.dart';
import '../widgets/track_map.dart';
import 'new_segment_screen.dart';
import 'video_screen.dart';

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
    final name = await askText(
      context,
      title: 'Đổi tên',
      label: 'Tên buổi tập',
      yes: 'Lưu tên',
      initial: activity.name,
      maxLength: maxNameLength,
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
                  failure: activity.trackSaved
                      ? 'Không đọc được dữ liệu'
                      : 'Chưa tải được đường đi',
                  waiting: activity.trackSaved
                      ? const SizedBox.shrink()
                      : const Center(child: CircularProgressIndicator()),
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
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: 'Tạo video',
                    onPressed: activity.distanceM > 0
                        ? () => Navigator.push(
                            context,
                            VideoScreen.route(activity),
                          )
                        : null,
                  ),
                ),
                Expanded(
                  child: PrimaryButton(
                    label: 'Xuất GPX',
                    onPressed: activity.distanceM > 0
                        ? () => _export(context)
                        : null,
                  ),
                ),
              ],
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
    final signedIn = AppScope.of(context).workspace.segments != null;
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
              if (summary.kept.isNotEmpty) ...[
                MapPanel(
                  MapContent.track(
                    activity.name,
                    summary,
                    color: TrienColors.light.ramp(sport).$2,
                  ),
                ),
                const SizedBox(height: TrienSpace.cardGap),
              ],
              if (activity.uploadError != null) ...[
                Panel(
                  child: Text(
                    'Buổi này không tải lên được nên chỉ có trên máy này.',
                    style: TrienText.body.copyWith(color: colors.ink),
                  ),
                ),
                const SizedBox(height: TrienSpace.cardGap),
              ] else if (signedIn) ...[
                RankingPanel(activity: activity),
                const SizedBox(height: TrienSpace.cardGap),
              ],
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
                      if (signedIn && activity.uploadError == null)
                        _NewSegmentButton(activity.id),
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

/// Máy chủ cắt đoạn từ bản nó đang giữ, nên buổi tập phải tải lên trước.
class _NewSegmentButton extends StatefulWidget {
  const _NewSegmentButton(this.activityId);

  final String activityId;

  @override
  State<_NewSegmentButton> createState() => _NewSegmentButtonState();
}

class _NewSegmentButtonState extends State<_NewSegmentButton> {
  late final _pending = AppScope.of(context).store
      .watchPending(widget.activityId);

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _pending,
    builder: (context, snapshot) {
      final uploaded = snapshot.data?.contains(ChangeKind.create) == false;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QuietButton(
            label: 'Tạo đoạn đường',
            onPressed: uploaded
                ? () => Navigator.push(
                    context,
                    NewSegmentScreen.route(widget.activityId),
                  )
                : null,
          ),
          if (snapshot.hasData && !uploaded)
            Text(
              'Chờ buổi tập tải lên xong.',
              textAlign: TextAlign.center,
              style: TrienText.caption.copyWith(
                color: TrienColors.of(context).secondary,
              ),
            ),
        ],
      );
    },
  );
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
