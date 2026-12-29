import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../recording/live_recording.dart';
import '../recording/location_source.dart';
import '../recording/recording_controller.dart';
import '../track/track_point.dart';
import '../widgets/controls.dart';
import '../widgets/race_panel.dart';
import '../widgets/sky.dart';
import '../widgets/sport.dart';

/// Đóng màn hình này không dừng việc ghi. Khi buổi tập được lưu, trả về id.
class RecordScreen extends StatefulWidget {
  const RecordScreen({this.resume = false, super.key});

  /// Tiếp tục buổi dang dở ngay khi mở.
  final bool resume;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  late final _recording = AppScope.of(context).recording;
  Sport _sport = Sport.run;
  LocationProblem? _problem;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Kỷ lục có thể vừa đổi sau lần đồng bộ gần nhất.
    unawaited(AppScope.of(context).workspace.races?.refresh());
    if (widget.resume) _begin(_recording.resume);
  }

  Future<void> _begin(Future<LocationProblem?> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      final problem = await action();
      if (mounted) setState(() => _problem = problem);
    } on Object {
      if (mounted) tell(context, 'Không bắt đầu được. Bạn thử lại nhé.');
    } finally {
      _busy = false;
    }
  }

  Future<void> _finish() async {
    if (_busy) return;
    _busy = true;
    try {
      if (_recording.tooShort) {
        final save = await ask(
          context,
          title: 'Buổi tập rất ngắn',
          message: 'Buổi này dưới 100 m hoặc dưới 1 phút. Bạn có muốn lưu?',
          yes: 'Lưu',
          no: 'Bỏ',
        );
        if (save == null) return;
        if (!save) {
          await _recording.discard();
          if (mounted) Navigator.maybePop(context);
          return;
        }
      }
      final id = await _recording.finish();
      if (mounted && Navigator.canPop(context)) Navigator.pop(context, id);
    } on Object {
      if (mounted) {
        tell(context, 'Chưa lưu được. Buổi tập vẫn còn, bạn thử lại nhé.');
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _confirmFinish() async {
    final yes = await ask(
      context,
      title: 'Kết thúc buổi tập?',
      message: 'Sau khi kết thúc sẽ không ghi tiếp vào buổi này được.',
      yes: 'Kết thúc',
      no: 'Ghi tiếp',
    );
    if (yes == true) await _finish();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Sky(
        strength: 1,
        child: SafeArea(
          child: LiveRecording(
            builder: (context, recording) => CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      TrienSpace.margin,
                      8,
                      TrienSpace.margin,
                      16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: RoundButton(
                            icon: Icons.keyboard_arrow_down_rounded,
                            tooltip: 'Đóng',
                            onPressed: () => Navigator.maybePop(context),
                          ),
                        ),
                        if (recording.phase == RecordingPhase.idle)
                          ..._chooser(context)
                        else
                          ..._figures(context, recording),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _chooser(BuildContext context) {
    final colors = TrienColors.of(context);
    return [
      const SizedBox(height: 24),
      Text(
        'Hôm nay tập gì?',
        style: TrienText.screenTitle.copyWith(color: colors.ink),
      ),
      const SizedBox(height: 20),
      for (final sport in Sport.values)
        Padding(
          padding: const EdgeInsets.only(bottom: TrienSpace.cardGap),
          child: _SportTile(
            sport: sport,
            selected: sport == _sport,
            onTap: () => setState(() => _sport = sport),
          ),
        ),
      const Spacer(),
      if (_problem case final problem?) ...[
        _ProblemPanel(
          problem: problem,
          onOpenSettings: () => _recording.openSettings(problem),
        ),
        const SizedBox(height: 16),
      ],
      PrimaryButton(
        label: 'Bắt đầu',
        icon: Icons.play_arrow_rounded,
        onPressed: () => _begin(() => _recording.start(_sport)),
      ),
    ];
  }

  List<Widget> _figures(BuildContext context, RecordingController recording) {
    final colors = TrienColors.of(context);
    final paused = recording.phase == RecordingPhase.paused;
    final sport = recording.sport!;
    return [
      const SizedBox(height: 16),
      Center(child: _Status(recording: recording)),
      const Spacer(),
      Semantics(
        label: 'Quãng đường',
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatKm(recording.distanceM, decimals: 2),
            style: TrienText.heroFigure.copyWith(
              color: colors.ink,
              fontSize: 136,
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text(
        'KM · ${sport.label.toUpperCase()}',
        textAlign: TextAlign.center,
        style: TrienText.legend.copyWith(color: colors.secondary),
      ),
      const SizedBox(height: 36),
      Row(
        children: [
          Expanded(
            child: _Figure(
              value: formatDuration(recording.moving),
              legend: 'THỜI GIAN',
            ),
          ),
          Expanded(
            child: _Figure(
              value: formatEffort(sport, recording.moving, recording.distanceM),
              legend: effortUnit(sport).toUpperCase(),
            ),
          ),
        ],
      ),
      if (recording.race case final race?) ...[
        const SizedBox(height: 24),
        RacePanel(race),
      ],
      const Spacer(flex: 2),
      if (_problem case final problem? when paused) ...[
        _ProblemPanel(
          problem: problem,
          onOpenSettings: () => recording.openSettings(problem),
        ),
        const SizedBox(height: 16),
      ],
      if (recording.saveFailed) ...[
        const _Notice(
          'Không lưu được điểm mới. Máy có thể đã hết bộ nhớ trống.',
        ),
        const SizedBox(height: 16),
      ],
      PrimaryButton(
        label: paused ? 'Tiếp tục' : 'Tạm dừng',
        icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
        onPressed: () => paused
            ? _begin(recording.resume)
            : _begin(() async {
                await recording.pause();
                return null;
              }),
      ),
      const SizedBox(height: 12),
      _HoldButton(onHeld: _finish, onAccessibleTap: _confirmFinish),
    ];
  }
}

class _SportTile extends StatelessWidget {
  const _SportTile({
    required this.sport,
    required this.selected,
    required this.onTap,
  });

  final Sport sport;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Panel(
        onTap: onTap,
        child: Row(
          children: [
            SportBadge(sport: sport, size: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                sport.label,
                style: TrienText.outingName.copyWith(color: colors.ink),
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? colors.ink : colors.tertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.recording});

  final RecordingController recording;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final (text, color) = switch ((recording.phase, recording.signal)) {
      (RecordingPhase.paused, _) => ('Đang tạm dừng', colors.tertiary),
      (_, GpsSignal.good) => ('GPS tốt', colors.hikeHigh),
      (_, GpsSignal.searching) => ('Đang tìm GPS', colors.runLow),
      (_, GpsSignal.off) => ('GPS đang tắt', colors.runHigh),
    };
    return Semantics(
      liveRegion: true,
      child: Panel(
        radius: 99,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(text, style: TrienText.body.copyWith(color: colors.ink)),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.legend});

  final String value;
  final String legend;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TrienText.screenTitle.copyWith(color: colors.ink),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          legend,
          textAlign: TextAlign.center,
          style: TrienText.legend.copyWith(color: colors.secondary),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: TrienText.body.copyWith(color: colors.ink)),
            if (action case final action?)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                ),
                child: Text(action),
              ),
          ],
        ),
      ),
    );
  }
}

class _ProblemPanel extends StatelessWidget {
  const _ProblemPanel({required this.problem, required this.onOpenSettings});

  final LocationProblem problem;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) => switch (problem) {
    LocationProblem.serviceOff => _Notice(
      'Vị trí của máy đang tắt. Bật lên rồi bấm bắt đầu lại.',
      action: 'Bật vị trí',
      onAction: onOpenSettings,
    ),
    LocationProblem.denied => _Notice(
      AppScope.of(context).account.user == null
          ? 'Triền cần quyền vị trí để ghi đường chạy. Dữ liệu chỉ nằm trên '
                'máy này.'
          : 'Triền cần quyền vị trí để ghi đường chạy.',
    ),
    LocationProblem.deniedForever => _Notice(
      'Quyền vị trí đang bị chặn. Hãy cho phép trong cài đặt của máy.',
      action: 'Mở cài đặt',
      onAction: onOpenSettings,
    ),
    LocationProblem.approximateOnly => _Notice(
      'Cần vị trí chính xác. Vị trí gần đúng lệch vài trăm mét nên không '
      'ghi được đường chạy.',
      action: 'Mở cài đặt',
      onAction: onOpenSettings,
    ),
  };
}

/// Phải giữ 1 giây, để không kết thúc nhầm khi điện thoại ở trong túi.
class _HoldButton extends StatefulWidget {
  const _HoldButton({required this.onHeld, required this.onAccessibleTap});

  final VoidCallback onHeld;

  /// Trình đọc màn hình không giữ nút được.
  final VoidCallback onAccessibleTap;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
    // Vẫn phải giữ đủ 1 giây khi máy tắt hiệu ứng chuyển động.
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener(_onStatus);
  bool _hint = false;

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _progress.reset();
    widget.onHeld();
  }

  void _release() {
    if (!_progress.isAnimating) return;
    _progress.reset();
    setState(() => _hint = true);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return Semantics(
      key: const Key('finish'),
      container: true,
      button: true,
      excludeSemantics: true,
      label: 'Kết thúc',
      onTap: widget.onAccessibleTap,
      child: Listener(
        onPointerDown: (_) => _progress.forward(from: 0),
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: ColoredBox(
            color: colors.surface,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _progress,
                    builder: (context, _) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: _progress.value,
                      child: ColoredBox(
                        color: colors.runHigh.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: TrienSpace.ctaHeight,
                    minWidth: double.infinity,
                  ),
                  child: Center(
                    child: Text(
                      _hint ? 'Giữ 1 giây để kết thúc' : 'Giữ để kết thúc',
                      textAlign: TextAlign.center,
                      style: TrienText.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
