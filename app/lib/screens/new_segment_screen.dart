import 'dart:math';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../account/account_errors.dart';
import '../app/app_scope.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../track/privacy.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';
import '../widgets/controls.dart';
import '../widgets/figure.dart';
import '../widgets/loaded.dart';
import '../widgets/profile_chart.dart';
import '../widgets/sky.dart';
import 'segment_screen.dart';

const _minLengthM = 300.0;
const _maxLengthM = 20000.0;
const _maxNameLength = 60;

/// Chọn một khoảng của buổi tập để làm đoạn đường chung.
class NewSegmentScreen extends StatelessWidget {
  const NewSegmentScreen({required this.activityId, super.key});

  final String activityId;

  static Route<void> route(String activityId) => MaterialPageRoute(
    builder: (_) => NewSegmentScreen(activityId: activityId),
  );

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final store = AppScope.of(context).store;
    return Scaffold(
      body: Sky(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              TrienSpace.margin,
              8,
              TrienSpace.margin,
              24,
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: RoundButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Quay lại',
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Đoạn đường mới',
                style: TrienText.screenTitle.copyWith(color: colors.ink),
              ),
              const SizedBox(height: 6),
              Loaded(
                source: () => Stream.fromFuture(() async {
                  final points = await store.pointsOf(activityId);
                  final sport = (await store.find(activityId))!.sport;
                  final summary = TrackSummary.of(points, sport);
                  return (
                    sport: sport,
                    summary: summary,
                    open: openRanges(points, summary),
                  );
                }()),
                builder: (context, track) =>
                    track.open.any((it) => it.toM - it.fromM >= _minLengthM)
                    ? _Form(
                        activityId: activityId,
                        sport: track.sport,
                        summary: track.summary,
                        open: track.open,
                      )
                    : Text(
                        'Buổi này không có chỗ nào đủ 300 m nằm ngoài vùng '
                        'giữ kín.',
                        style: TrienText.body.copyWith(color: colors.ink),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Form extends StatefulWidget {
  const _Form({
    required this.activityId,
    required this.sport,
    required this.summary,
    required this.open,
  });

  final String activityId;
  final Sport sport;
  final TrackSummary summary;
  final List<OpenRange> open;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  /// Thanh trượt thụt vào mỗi bên chừng này, nên biểu đồ cũng vậy.
  static const _inset = 24.0;

  /// Giữ nguyên khi bấm lại, để mất phản hồi không tạo ra hai đoạn.
  final _id = const Uuid().v4();
  final _name = TextEditingController();
  late OpenRange _range = _longest();
  bool _busy = false;

  OpenRange _longest() {
    final (:fromM, :toM) = widget.open.reduce(
      (a, b) => b.toM - b.fromM > a.toM - a.fromM ? b : a,
    );
    // Vạch nằm sát vùng giữ kín thì lần sau xuất phát lệch vài chục mét là
    // không được tính.
    final inset = min(100.0, (toM - fromM - _minLengthM) / 2);
    return (
      fromM: fromM + inset,
      toM: min(toM - inset, fromM + inset + _maxLengthM),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _choose(RangeValues values) {
    final first = widget.open.first.fromM;
    final last = widget.open.last.toM;
    setState(
      () => _range = (
        fromM: values.start.clamp(first, last),
        toM: values.end.clamp(first, last),
      ),
    );
  }

  /// Lý do khoảng đang chọn không dùng được.
  String? get _problem {
    final (:fromM, :toM) = _range;
    if (toM - fromM < _minLengthM) return 'Đoạn phải dài ít nhất 300 m.';
    if (toM - fromM > _maxLengthM) return 'Đoạn dài nhất là 20 km.';
    final inside = widget.open.any((it) => fromM >= it.fromM && toM <= it.toM);
    return inside ? null : 'Khoảng này đi qua chỗ tạm dừng hoặc vùng giữ kín.';
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      final segment = await AppScope.of(context).workspace.segments!.create(
        id: _id,
        activityId: widget.activityId,
        name: oneLine(_name.text),
        fromM: _range.fromM,
        toM: _range.toM,
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        SegmentScreen.route(segment.id),
      ).ignore();
    } on Object catch (error) {
      if (mounted) tell(context, accountError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _km(double metres) => formatKm(metres, decimals: 2);

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final (:fromM, :toM) = _range;
    final distanceM = widget.summary.distanceM;
    final note = TrienText.caption.copyWith(
      color: colors.secondary,
      fontSize: 14,
    );
    // RangeSlider làm tròn bước của trình đọc màn hình tới 1%, nên nhỏ hơn
    // 1% thì có thể đứng yên.
    final stepM = max(50, distanceM / 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Mọi người dùng Triền sẽ thấy hình dạng và vị trí đoạn này. '
          'Tạo xong không sửa được đường đi.',
          style: note,
        ),
        const SizedBox(height: 18),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: TrienSpace.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _inset),
                child: ProfileChart(
                  summary: widget.summary,
                  sport: widget.sport,
                  open: widget.open,
                  selection: _range,
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: _inset,
                  ),
                  activeTrackColor: colors.ink,
                  inactiveTrackColor: colors.well,
                  activeTickMarkColor: Colors.transparent,
                  inactiveTickMarkColor: Colors.transparent,
                ),
                child: RangeSlider(
                  values: RangeValues(fromM, toM),
                  max: distanceM,
                  divisions: max(1, (distanceM / stepM).round()),
                  semanticFormatterCallback: (value) =>
                      (value - fromM).abs() < (value - toM).abs()
                      ? 'Bắt đầu ở km ${_km(value)}'
                      : 'Kết thúc ở km ${_km(value)}',
                  onChanged: _busy ? null : _choose,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _inset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Figure(_km(toM - fromM), unit: 'km'),
                    const SizedBox(height: 4),
                    Text(
                      'Từ km ${_km(fromM)} đến km ${_km(toM)}',
                      style: TrienText.body.copyWith(color: colors.ink),
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _problem ??
                            '200 m quanh nơi bắt đầu và kết thúc được giữ kín.',
                        style: _problem == null
                            ? note
                            : TrienText.body.copyWith(
                                color: Theme.of(context).colorScheme.error,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: TrienSpace.cardGap),
        Panel(
          child: TextField(
            controller: _name,
            maxLength: _maxNameLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Tên đoạn đường'),
          ),
        ),
        const SizedBox(height: 18),
        ListenableBuilder(
          listenable: _name,
          builder: (context, _) => PrimaryButton(
            label: _busy ? 'Đang tạo' : 'Tạo đoạn đường',
            onPressed: _busy || _problem != null || oneLine(_name.text).isEmpty
                ? null
                : _create,
          ),
        ),
      ],
    );
  }
}
