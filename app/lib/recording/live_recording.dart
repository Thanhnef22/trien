import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/app_scope.dart';
import 'recording_controller.dart';

/// Vẽ lại khi buổi tập thay đổi, và mỗi giây trong lúc đồng hồ chạy.
class LiveRecording extends StatefulWidget {
  const LiveRecording({required this.builder, super.key});

  final Widget Function(BuildContext context, RecordingController recording)
  builder;

  @override
  State<LiveRecording> createState() => _LiveRecordingState();
}

class _LiveRecordingState extends State<LiveRecording> {
  late final _recording = AppScope.of(context).recording;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _recording.addListener(_changed);
    _syncTimer();
  }

  void _changed() {
    _syncTimer();
    setState(() {});
  }

  void _syncTimer() {
    if (_recording.phase != RecordingPhase.recording) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recording.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _recording);
}
