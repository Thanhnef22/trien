import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../track/privacy.dart';
import '../track/track_summary.dart';
import '../video/story.dart';
import '../video/video_file.dart';
import '../widgets/controls.dart';
import '../widgets/loaded.dart';
import '../widgets/sky.dart';

typedef WriteVideo = Future<String> Function(
  Story story, {
  required void Function(double done) onProgress,
  required bool Function() cancelled,
});
typedef ShareVideo = Future<void> Function(String path);

Future<void> shareVideo(String path) => SharePlus.instance.share(
  ShareParams(files: [XFile(path, mimeType: 'video/mp4')]),
);

/// Xem trước dải 3D đang xoay, rồi tạo video để chia sẻ.
class VideoScreen extends StatefulWidget {
  const VideoScreen({
    required this.activity,
    this.write = writeVideo,
    this.share = shareVideo,
    super.key,
  });

  final Activity activity;
  final WriteVideo write;
  final ShareVideo share;

  static Route<void> route(Activity activity) =>
      MaterialPageRoute(builder: (_) => VideoScreen(activity: activity));

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: videoSeconds),
  );

  /// Trống khi không đang tạo.
  double? _done;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Máy tắt hiệu ứng chuyển động thì bản xem trước đứng yên.
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  Future<TrackSummary> _open(ActivityStore store) async {
    final points = await store.pointsOf(widget.activity.id);
    return openTrack(points, TrackSummary.of(points, widget.activity.sport));
  }

  Future<void> _create(Story story) async {
    setState(() => _done = 0);
    _turn.stop();
    try {
      final path = await widget.write(
        story,
        onProgress: (done) {
          if (mounted) setState(() => _done = done);
        },
        cancelled: () => !mounted,
      );
      if (mounted) await widget.share(path);
    } on Object {
      if (mounted) tell(context, 'Chưa tạo được video. Bạn thử lại nhé.');
    } finally {
      if (mounted) {
        setState(() => _done = null);
        if (!MediaQuery.disableAnimationsOf(context)) _turn.repeat();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final store = AppScope.of(context).store;
    return Scaffold(
      body: Sky(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    RoundButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Quay lại',
                      onPressed: () => Navigator.maybePop(context),
                    ),
                    Expanded(
                      child: Text(
                        'Video để chia sẻ',
                        textAlign: TextAlign.center,
                        style: TrienText.rowTitle.copyWith(color: colors.ink),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Loaded<TrackSummary>(
                    source: () => Stream.fromFuture(_open(store)),
                    waiting: const Center(child: CircularProgressIndicator()),
                    builder: (context, track) =>
                        _body(context, Story(widget.activity, track, colors)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Story story) {
    final colors = TrienColors.of(context);
    if (story.empty) {
      return Center(
        child: Text(
          'Buổi này quá ngắn. Video luôn bỏ 200 m quanh nơi bắt đầu và kết '
          'thúc để giữ kín chỗ ở, nên không còn gì để vẽ.',
          textAlign: TextAlign.center,
          style: TrienText.body.copyWith(color: colors.ink),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Semantics(
            image: true,
            label: 'Xem trước video: dải địa hình 3D xoay một vòng',
            child: FittedBox(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(TrienRadius.card),
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: Story.size,
                    painter: _StoryPainter(story, _turn),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Video không có bản đồ, tên buổi hay ngày giờ, và đã bỏ 200 m quanh '
          'nơi bắt đầu và kết thúc.',
          textAlign: TextAlign.center,
          style: TrienText.caption.copyWith(
            color: colors.secondary,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 12),
        PrimaryButton(
          label: switch (_done) {
            final done? => 'Đang tạo ${(done * 100).floor()}%',
            null => 'Tạo và chia sẻ',
          },
          onPressed: _done == null ? () => _create(story) : null,
        ),
      ],
    );
  }
}

class _StoryPainter extends CustomPainter {
  _StoryPainter(this.story, this.turn) : super(repaint: turn);

  final Story story;
  final Animation<double> turn;

  @override
  void paint(Canvas canvas, Size size) => story.paint(canvas, turn.value);

  @override
  bool shouldRepaint(_StoryPainter old) => old.story != story;
}
