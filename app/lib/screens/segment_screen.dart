import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../account/account_errors.dart';
import '../app/app_scope.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../ribbon/ribbon_view.dart';
import '../segments/segment_api.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';
import '../widgets/controls.dart';
import '../widgets/figure.dart';
import '../widgets/sky.dart';
import '../widgets/sport.dart';
import '../widgets/track_map.dart';
import 'detail_screen.dart';

/// Một đoạn đường và bảng xếp hạng của nó.
class SegmentScreen extends StatefulWidget {
  const SegmentScreen({required this.segmentId, super.key});

  final String segmentId;

  static Route<void> route(String segmentId) =>
      MaterialPageRoute(builder: (_) => SegmentScreen(segmentId: segmentId));

  @override
  State<SegmentScreen> createState() => _SegmentScreenState();
}

class _SegmentScreenState extends State<SegmentScreen> {
  static const _pollEvery = Duration(seconds: 3);
  static const _maxPolls = 20;

  late final SegmentApi _api = AppScope.of(context).workspace.segments!;
  SegmentDetail? _segment;
  TrackSummary? _shape;
  Object? _error;
  Timer? _timer;
  int _polls = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final segment = await _api.read(widget.segmentId);
      if (!mounted) return;
      setState(() {
        _segment = segment;
        _shape ??= _summaryOf(segment);
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
    // Mất mạng một lần thì vẫn hỏi tiếp.
    if ((_segment?.matching ?? false) && ++_polls < _maxPolls) {
      _timer = Timer(_pollEvery, _load);
    }
  }

  /// Giờ giả như đi đều 2 m/s, để bộ lọc tốc độ không bỏ điểm nào.
  static TrackSummary _summaryOf(SegmentDetail segment) {
    final points = <TrackPoint>[];
    for (final (:lat, :lng, :altitude) in segment.points) {
      TrackPoint at(DateTime time) => TrackPoint(
        lat: lat,
        lng: lng,
        altitude: altitude,
        accuracy: 0,
        time: time,
      );
      final last = points.lastOrNull;
      final start = last?.time ?? DateTime.utc(2000);
      final metres = last == null ? 0.0 : distanceBetween(last, at(start));
      points.add(at(start.add(Duration(milliseconds: (metres * 500).ceil()))));
    }
    return TrackSummary.of(points, segment.sport);
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context);
    final yes = await ask(
      context,
      title: 'Xóa đoạn đường này?',
      message: 'Đoạn và thành tích của bạn trên đoạn này sẽ mất hẳn.',
      yes: 'Xóa đoạn',
      no: 'Giữ lại',
      danger: true,
    );
    if (yes != true) return;
    try {
      await _api.delete(widget.segmentId);
      if (navigator.mounted) navigator.pop();
    } on Object catch (error) {
      if (mounted) tell(context, accountError(error));
    }
  }

  Future<void> _openActivity(String id) async {
    final store = AppScope.of(context).store;
    final here = await store.find(id) != null;
    if (!mounted) return;
    if (here) {
      await Navigator.push(context, DetailScreen.route(id));
      // Buổi tập có thể vừa bị tắt xếp hạng hoặc bị xóa.
      _timer?.cancel();
      if (mounted) await _load();
    } else {
      tell(context, 'Buổi này chưa về máy. Hãy đồng bộ rồi thử lại.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final segment = _segment;
    return Scaffold(
      body: Sky(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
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
                      child: Text(
                        segment?.name ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TrienText.rowTitle.copyWith(color: colors.ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (segment?.canDelete ?? false)
                      RoundButton(
                        icon: Icons.delete_outline_rounded,
                        tooltip: 'Xóa đoạn đường',
                        onPressed: _delete,
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
              Expanded(
                child: segment != null
                    ? _body(context, segment)
                    : Center(
                        child: _error == null
                            ? const CircularProgressIndicator()
                            : _Failure(_error!, onRetry: _load),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, SegmentDetail segment) {
    final colors = TrienColors.of(context);
    final note = TrienText.caption.copyWith(
      color: colors.secondary,
      fontSize: 14,
    );
    final SegmentDetail(:leaderboard, :me, :myEfforts) = segment;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        18,
        0,
        18,
        MediaQuery.paddingOf(context).bottom + 20,
      ),
      children: [
        SizedBox(
          height: 272,
          child: RibbonView(
            summary: _shape,
            sport: segment.sport,
            interactive: true,
            semanticLabel:
                'Dải địa hình ${segment.name}, dài '
                '${formatKm(segment.lengthM, decimals: 2)} km',
          ),
        ),
        const SizedBox(height: 10),
        Panel(
          radius: TrienRadius.strip,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      segment.sport.label.toUpperCase(),
                      style: TrienText.legend.copyWith(color: colors.secondary),
                    ),
                    if (segment.creatorName case final creator?) ...[
                      const SizedBox(height: 4),
                      Text('$creator tạo', style: note),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Figure(formatKm(segment.lengthM, decimals: 2), unit: 'km'),
            ],
          ),
        ),
        const SizedBox(height: TrienSpace.cardGap),
        MapPanel(
          MapContent(
            title: segment.name,
            color: TrienColors.light.ramp(segment.sport).$2,
            lines: [
              [
                for (final point in segment.points)
                  LatLng(point.lat, point.lng),
              ],
            ],
          ),
        ),
        const SizedBox(height: TrienSpace.cardGap),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Bảng xếp hạng',
                style: TrienText.rowTitle.copyWith(color: colors.ink),
              ),
              const SizedBox(height: 4),
              Text(
                segment.matching
                    ? 'Đang so với các buổi tập đã có'
                    : leaderboard.isEmpty
                    ? 'Chưa có ai trên bảng. Hãy bật xếp hạng cho một buổi '
                          'chạy hết đoạn này.'
                    : 'Lần tốt nhất của mỗi người. Tạm dừng vẫn tính giờ.',
                style: note,
              ),
              const SizedBox(height: 6),
              for (final standing in leaderboard) _StandingRow(standing),
              if (me != null && !leaderboard.any((row) => row.isMe)) ...[
                Divider(color: colors.hairline, height: 17),
                _StandingRow(me),
              ],
              const SizedBox(height: 10),
              Text(
                myEfforts.isEmpty
                    ? 'Muốn đua ở đây, hãy chạy hết đoạn trong một buổi có bật '
                          'xếp hạng. Từ lần sau, app sẽ so với kỷ lục đó.'
                    : 'Lần tới chạy qua đây, app cho biết bạn đang nhanh hay '
                          'chậm hơn kỷ lục của mình.',
                style: note,
              ),
            ],
          ),
        ),
        if (myEfforts.isNotEmpty) ...[
          const SizedBox(height: TrienSpace.cardGap),
          Panel(
            padding: const EdgeInsets.symmetric(
              vertical: TrienSpace.cardPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TrienSpace.cardPadding,
                  ),
                  child: Text(
                    'Các lần của bạn',
                    style: TrienText.rowTitle.copyWith(color: colors.ink),
                  ),
                ),
                for (final effort in myEfforts)
                  MergeSemantics(
                    child: InkWell(
                      onTap: () => _openActivity(effort.activityId),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: TrienSpace.cardPadding,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                formatDate(effort.date),
                                style: TrienText.body.copyWith(
                                  color: colors.ink,
                                ),
                              ),
                            ),
                            Text(
                              formatDuration(effort.elapsed),
                              style: TrienText.metric.copyWith(
                                color: colors.ink,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: colors.secondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure(this.error, {required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: TrienSpace.titleMargin),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          accountError(error),
          textAlign: TextAlign.center,
          style: TrienText.body.copyWith(color: TrienColors.of(context).ink),
        ),
        TextButton(
          onPressed: onRetry,
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Thử lại'),
        ),
      ],
    ),
  );
}

/// Hạng, tên, thời gian, ngày. Dòng của người xem có nền và chữ "bạn".
class _StandingRow extends StatelessWidget {
  const _StandingRow(this.standing);

  final Standing standing;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final Standing(:place, :name, :isMe) = standing;
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: isMe
            ? BoxDecoration(
                color: colors.well,
                borderRadius: BorderRadius.circular(TrienRadius.flag),
              )
            : null,
        child: Row(
          children: [
            SizedBox(
              width: scaler.scale(34),
              child: Text(
                '$place',
                semanticsLabel: 'Hạng $place',
                style: TrienText.metric.copyWith(color: colors.ink),
              ),
            ),
            Expanded(
              child: Text(
                name == null
                    ? 'Bạn'
                    : isMe
                    ? '$name (bạn)'
                    : name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TrienText.body.copyWith(color: colors.ink),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatDuration(standing.elapsed),
                  style: TrienText.metric.copyWith(color: colors.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  formatDate(standing.date),
                  style: TrienText.dataMono.copyWith(color: colors.secondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
