import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../account/account_controller.dart';
import '../account/account_errors.dart';
import '../app/app_scope.dart';
import '../app/theme.dart';
import '../recording/location_source.dart';
import '../segments/segment_api.dart';
import '../track/track_point.dart';
import '../widgets/controls.dart';
import '../widgets/segment_row.dart';
import '../widgets/sky.dart';
import '../widgets/track_map.dart';
import 'account/login_screen.dart';
import 'account/register_screen.dart';
import 'segment_screen.dart';

typedef _Found = ({TrackPoint here, List<SegmentSummary> segments});

/// Tìm các đoạn đường quanh chỗ đang đứng.
class SegmentsScreen extends StatefulWidget {
  const SegmentsScreen({super.key});

  @override
  State<SegmentsScreen> createState() => _SegmentsScreenState();
}

class _SegmentsScreenState extends State<SegmentsScreen> {
  _Found? _found;
  Object? _error;
  bool _busy = false;

  Future<void> _search() async {
    final AppScope(:recording, :workspace) = AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    _Found? found;
    Object? error;
    try {
      final here = await recording.location.current();
      final segments = await workspace.segments!.near(here.lat, here.lng);
      // Máy chủ chỉ biết vị trí đã làm tròn, nên xếp lại theo vị trí thật.
      segments.sort(
        (a, b) => distanceBetween(
          here,
          a.start,
        ).compareTo(distanceBetween(here, b.start)),
      );
      found = (here: here, segments: segments);
    } on Object catch (caught) {
      error = caught;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _found = found;
      _error = error;
    });
  }

  void _open(SegmentSummary segment) =>
      Navigator.push(context, SegmentScreen.route(segment.id)).ignore();

  static String _reason(Object error) => switch (error) {
    LocationUnavailable(problem: LocationProblem.serviceOff) =>
      'Vị trí của máy đang tắt. Hãy bật lên rồi tìm lại.',
    LocationUnavailable(problem: LocationProblem.deniedForever) =>
      'Quyền vị trí đang bị chặn. Hãy cho phép trong cài đặt của máy.',
    LocationUnavailable(problem: null) =>
      'Chưa bắt được vị trí. Hãy ra chỗ thoáng rồi thử lại.',
    LocationUnavailable() =>
      'Triền cần quyền vị trí để tìm đoạn đường quanh bạn.',
    _ => accountError(error),
  };

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final AppScope(:account, :workspace, :recording) = AppScope.of(context);
    final body = TrienText.body.copyWith(color: colors.ink);
    final note = TrienText.caption.copyWith(
      color: colors.secondary,
      fontSize: 14,
    );
    return Sky(
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            TrienSpace.margin,
            12,
            TrienSpace.margin,
            MediaQuery.paddingOf(context).bottom + 16,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
              child: Text(
                'Đoạn đường',
                style: TrienText.screenTitle.copyWith(color: colors.ink),
              ),
            ),
            if (account.state == AccountState.unavailable)
              Panel(
                child: Text(
                  'Bản này chưa nối với máy chủ nên chưa có đoạn đường.',
                  style: body,
                ),
              )
            else if (workspace.segments == null)
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'So thành tích trên cùng một đoạn đường',
                      style: TrienText.rowTitle.copyWith(color: colors.ink),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Cần tài khoản để tạo đoạn và lên bảng xếp hạng. Buổi '
                      'tập của bạn vẫn riêng tư, chỉ buổi bạn bật xếp hạng '
                      'mới được tính.',
                      style: note,
                    ),
                    const SizedBox(height: 14),
                    PrimaryButton(
                      label: 'Đăng nhập',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const LoginScreen(),
                        ),
                      ),
                    ),
                    QuietButton(
                      label: 'Tạo tài khoản',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const RegisterScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(switch ((_error, _found)) {
                        (final error?, _) => _reason(error),
                        (_, (here: _, segments: [])) =>
                          'Chưa có đoạn đường nào trong 10 km. Hãy mở một '
                              'buổi tập của bạn và tạo đoạn đầu tiên.',
                        _ =>
                          'Tìm trong 10 km quanh bạn. Máy chủ chỉ nhận vị '
                              'trí đã làm tròn, sai khoảng 1 km.',
                      }, style: _error == null ? note : body),
                    ),
                    const SizedBox(height: 14),
                    PrimaryButton(
                      label: _busy
                          ? 'Đang tìm'
                          : _found == null && _error == null
                          ? 'Tìm quanh đây'
                          : 'Tìm lại',
                      icon: Icons.near_me_rounded,
                      onPressed: _busy ? null : _search,
                    ),
                    if (_error case LocationUnavailable(problem: final problem?)
                        when problem != LocationProblem.denied)
                      QuietButton(
                        label: 'Mở cài đặt',
                        onPressed: () =>
                            recording.location.openSettings(problem),
                      ),
                  ],
                ),
              ),
              if (_found case (:final here, :final segments)
                  when segments.isNotEmpty) ...[
                const SizedBox(height: TrienSpace.cardGap),
                MapPanel(
                  MapContent(
                    title: 'Đoạn đường quanh đây',
                    here: LatLng(here.lat, here.lng),
                    pins: [
                      for (final segment in segments)
                        (
                          name: segment.name,
                          at: LatLng(segment.start.lat, segment.start.lng),
                          onTap: () => _open(segment),
                        ),
                    ],
                  ),
                ),
                for (final segment in segments) ...[
                  const SizedBox(height: TrienSpace.cardGap),
                  SegmentRow(
                    key: ValueKey(segment.id),
                    segment: segment,
                    here: here,
                    onTap: () => _open(segment),
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}
