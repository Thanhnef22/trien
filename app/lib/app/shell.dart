import 'dart:async';

import 'package:flutter/material.dart';

import '../account/account_controller.dart';
import '../recording/live_recording.dart';
import '../recording/recording_controller.dart';
import '../screens/detail_screen.dart';
import '../screens/logbook_screen.dart';
import '../screens/month_screen.dart';
import '../screens/record_screen.dart';
import '../screens/segments_screen.dart';
import '../screens/today_screen.dart';
import '../widgets/controls.dart';
import 'app_scope.dart';
import 'format.dart';
import 'theme.dart';

/// Kết thúc buổi tập thì mở luôn chi tiết của buổi đó.
Future<void> openRecorder(BuildContext context, {bool resume = false}) async {
  final navigator = Navigator.of(context);
  final id = await navigator.push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => RecordScreen(resume: resume),
    ),
  );
  if (id != null && navigator.mounted) {
    unawaited(navigator.push(DetailScreen.route(id)));
  }
}

/// Bốn tab chính và nút ghi buổi tập.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  /// App có thể nằm trong máy qua đêm, nên mở lại thì tính lại "hôm nay".
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        setState(() {});
        AppScope.of(context).workspace.sync?.sync();
      },
    );
    _restore();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final AppScope(:recording, :account) = AppScope.of(context);
    if (account.takeGuestQuestion()) return _askAboutGuest(account);
    try {
      if (!await recording.restore() || !mounted) return;
      final resume = await showModalBottomSheet<bool>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        isScrollControlled: true,
        backgroundColor: TrienColors.of(context).surface,
        builder: (_) => _UnfinishedSheet(recording: recording),
      );
      if (resume == true && mounted) await openRecorder(context, resume: true);
    } on Object {
      if (mounted) {
        tell(context, 'Không đọc được dữ liệu. Bạn đóng app rồi mở lại nhé.');
      }
    }
  }

  Future<void> _askAboutGuest(AccountController account) async {
    // Hộp thoại chỉ mở được sau khi dựng xong khung hình đầu.
    await null;
    if (!mounted) return;
    final yes = await ask(
      context,
      title: 'Chuyển ${account.guestActivities} buổi trên máy vào tài khoản?',
      message: 'Các buổi ghi trước khi đăng nhập sẽ được sao lưu.',
      yes: 'Chuyển',
      no: 'Để sau',
    );
    if (yes != true) return;
    try {
      await account.moveGuestActivities();
    } on Object {
      if (mounted) tell(context, 'Chưa chuyển hết. Bạn thử lại trong Cài đặt.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _tab,
        children: [
          TodayScreen(onStart: () => openRecorder(context)),
          // Không const, để dựng lại được theo ngày mới.
          LogbookScreen(),
          MonthScreen(),
          const SegmentsScreen(),
        ],
      ),
      bottomNavigationBar: _Dock(
        selected: _tab,
        onSelect: (tab) => setState(() => _tab = tab),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    Widget tab(int index, IconData icon, String label) {
      final color = index == selected ? colors.ink : colors.secondary;
      return Expanded(
        child: Semantics(
          button: true,
          selected: index == selected,
          child: InkResponse(
            onTap: () => onSelect(index),
            radius: 40,
            child: Opacity(
              opacity: index == selected ? 1 : 0.75,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 23, color: color),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TrienText.tab.copyWith(color: color),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      minimum: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TrienSpace.margin),
        child: SizedBox(
          // Nút tròn nhô lên khỏi thanh.
          height: TrienSpace.dockHeight + 6,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  shadows: [
                    BoxShadow(
                      color: colors.shadowTint.withValues(alpha: 0.14),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Material(
                  color: colors.surface,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    height: TrienSpace.dockHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          tab(0, Icons.landscape_rounded, 'HÔM NAY'),
                          tab(1, Icons.menu_book_rounded, 'NHẬT KÝ'),
                          const SizedBox(width: TrienSpace.startButton + 12),
                          tab(2, Icons.layers_rounded, 'THÁNG'),
                          tab(3, Icons.route_rounded, 'ĐOẠN ĐƯỜNG'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const Align(
                alignment: Alignment.topCenter,
                child: _StartButton(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartButton extends StatelessWidget {
  const _StartButton();

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return LiveRecording(
      builder: (context, recording) {
        final idle = recording.phase == RecordingPhase.idle;
        final time = formatDuration(recording.moving);
        return Semantics(
          button: true,
          excludeSemantics: true,
          label: switch (recording.phase) {
            RecordingPhase.idle => 'Ghi buổi tập mới',
            RecordingPhase.recording => 'Đang ghi, $time',
            RecordingPhase.paused => 'Đang tạm dừng, $time',
          },
          onTap: () => openRecorder(context),
          child: GestureDetector(
            onTap: () => openRecorder(context),
            child: Container(
              width: TrienSpace.startButton,
              height: TrienSpace.startButton,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.runLow, colors.runHigh],
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.runHigh.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: idle
                  ? const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 32,
                    )
                  : Padding(
                      padding: const EdgeInsets.all(6),
                      child: FittedBox(
                        child: Text(
                          time,
                          style: TrienText.metric.copyWith(
                            color: TrienColors.light.ink,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}

/// Trả `true` nếu người dùng muốn ghi tiếp.
class _UnfinishedSheet extends StatefulWidget {
  const _UnfinishedSheet({required this.recording});

  final RecordingController recording;

  @override
  State<_UnfinishedSheet> createState() => _UnfinishedSheetState();
}

class _UnfinishedSheetState extends State<_UnfinishedSheet> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) Navigator.pop(context, false);
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      tell(context, 'Chưa làm được. Buổi tập vẫn còn, bạn thử lại nhé.');
    }
  }

  Future<void> _delete() async {
    final yes = await ask(
      context,
      title: 'Xóa buổi tập này?',
      message: 'Đường chạy và số liệu sẽ mất hẳn, không lấy lại được.',
      yes: 'Xóa buổi tập',
      no: 'Giữ lại',
      danger: true,
    );
    if (yes == true) await _run(widget.recording.discard);
  }

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final recording = widget.recording;
    return PopScope(
      canPop: false,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Còn buổi tập chưa kết thúc',
                style: TrienText.outingName.copyWith(color: colors.ink),
              ),
              const SizedBox(height: 6),
              Text(
                'App đã đóng giữa buổi. Đã ghi được '
                '${formatKm(recording.distanceM)} km trong '
                '${formatDuration(recording.moving)}.',
                style: TrienText.caption.copyWith(
                  color: colors.secondary,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Tiếp tục',
                onPressed: _busy ? null : () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 6),
              QuietButton(
                label: 'Kết thúc và lưu',
                onPressed: _busy ? null : () => _run(recording.finish),
              ),
              QuietButton(
                label: 'Xóa',
                danger: true,
                onPressed: _busy ? null : _delete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
