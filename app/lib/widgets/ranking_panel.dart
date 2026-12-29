import 'dart:async';

import 'package:flutter/material.dart';

import '../account/account_errors.dart';
import '../app/app_scope.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../data/database.dart';
import '../data/sync_engine.dart';
import '../screens/segment_screen.dart';
import '../segments/segment_api.dart';
import 'controls.dart';

/// Công tắc xếp hạng của một buổi tập và thành tích máy chủ tính được. Chỉ
/// dùng khi đã đăng nhập.
class RankingPanel extends StatefulWidget {
  const RankingPanel({required this.activity, super.key});

  final Activity activity;

  @override
  State<RankingPanel> createState() => _RankingPanelState();
}

class _RankingPanelState extends State<RankingPanel> {
  static const _pollEvery = Duration(seconds: 3);
  static const _maxPolls = 20;

  late final _scope = AppScope.of(context);
  late final StreamSubscription<Set<ChangeKind>> _changes;

  /// Trống khi chưa biết còn thay đổi nào chờ gửi không.
  Set<ChangeKind>? _pending;
  ActivityEfforts? _result;
  Object? _error;
  Timer? _timer;
  int _polls = 0;

  /// Tăng mỗi lần hỏi lại từ đầu, để bỏ câu trả lời của lần trước.
  int _round = 0;

  bool get _waitingToSend =>
      _pending == null ||
      _pending!.contains(ChangeKind.create) ||
      _pending!.contains(ChangeKind.rank);

  @override
  void initState() {
    super.initState();
    _changes = _scope.store.watchPending(widget.activity.id).listen((pending) {
      setState(() => _pending = pending);
      _start();
    });
  }

  @override
  void didUpdateWidget(RankingPanel old) {
    super.didUpdateWidget(old);
    if (old.activity.ranked != widget.activity.ranked) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_changes.cancel());
    super.dispose();
  }

  /// Hỏi lại từ đầu; chỉ khi máy chủ đã biết buổi này được xếp hạng.
  void _start() {
    _timer?.cancel();
    _polls = 0;
    _round++;
    setState(() {
      _result = null;
      _error = null;
    });
    if (widget.activity.ranked && !_waitingToSend) unawaited(_load());
  }

  Future<void> _load() async {
    final polls = ++_polls;
    final round = _round;
    ActivityEfforts? result;
    Object? error;
    try {
      result = await _scope.workspace.segments!.effortsOf(widget.activity.id);
    } on Object catch (caught) {
      error = caught;
    }
    // Đã rời màn hình, hoặc đã hỏi lại từ đầu trong lúc chờ.
    if (!mounted || round != _round || !widget.activity.ranked) return;
    setState(() {
      _result = result;
      _error = error;
    });
    if (result?.status == EffortStatus.pending && polls < _maxPolls) {
      _timer = Timer(_pollEvery, _load);
    }
  }

  Future<void> _set(bool ranked) async {
    try {
      await _scope.store.setRanked(widget.activity.id, ranked);
    } on Object {
      if (mounted) tell(context, 'Chưa đổi được. Bạn thử lại nhé.');
    }
  }

  String? _message(SyncState sync) {
    final Activity(:ranked, :imported) = widget.activity;
    if (imported) {
      return 'Buổi nhập từ GPX không được xếp hạng, vì tệp có thể bị sửa.';
    }
    final stuck = sync == SyncState.waiting || sync == SyncState.failed;
    if (!ranked) {
      return stuck && (_pending?.contains(ChangeKind.rank) ?? false)
          ? 'Chưa gửi được. Thành tích vẫn còn trên bảng cho tới khi có mạng.'
          : 'Người khác thấy tên hiển thị, thành tích và ngày. '
                'Không ai thấy đường chạy của bạn.';
    }
    if (_waitingToSend) {
      return stuck
          ? 'Chưa gửi được. Thành tích sẽ được tính khi có mạng.'
          : 'Đang gửi lên máy chủ';
    }
    if (_error case final error?) return accountError(error);
    return switch (_result?.status) {
      EffortStatus.failed =>
        'Chưa tính được thành tích. Hãy tắt rồi bật lại xếp hạng để thử lại.',
      EffortStatus.pending when _polls >= _maxPolls =>
        'Máy chủ còn đang tính. Bạn mở lại sau nhé.',
      EffortStatus.done when _result!.efforts.isEmpty =>
        'Buổi này chưa đi hết đoạn đường nào.',
      EffortStatus.done => null,
      _ => 'Đang tính thành tích',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final Activity(:ranked, :imported) = widget.activity;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Xếp hạng',
              style: TrienText.rowTitle.copyWith(color: colors.ink),
            ),
            value: ranked,
            onChanged: imported ? null : _set,
          ),
          ValueListenableBuilder(
            valueListenable: _scope.workspace.sync!.state,
            builder: (context, sync, _) => switch (_message(sync)) {
              final message? => Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TrienText.caption.copyWith(
                    color: colors.secondary,
                    fontSize: 14,
                  ),
                ),
              ),
              null => const SizedBox.shrink(),
            },
          ),
          if (_error != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _start,
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Thử lại'),
              ),
            ),
          for (final effort in _result?.efforts ?? const <SegmentEffort>[])
            MergeSemantics(
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  SegmentScreen.route(effort.segmentId),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          effort.segmentName,
                          style: TrienText.body.copyWith(color: colors.ink),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatDuration(effort.elapsed),
                        style: TrienText.metric.copyWith(color: colors.ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
