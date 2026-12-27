import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../track/gpx.dart';
import '../track/track_point.dart';
import '../widgets/controls.dart';
import '../widgets/sky.dart';
import '../widgets/sport.dart';
import 'detail_screen.dart';

typedef PickFile = Future<XFile?> Function();

/// Không lọc đuôi tệp: Android không biết loại GPX nên sẽ ẩn mất tệp.
Future<XFile?> pickFile() => openFile();

/// Nhập GPX và chọn giao diện sáng tối.
class DataScreen extends StatefulWidget {
  const DataScreen({this.pick = pickFile, super.key});

  final PickFile pick;

  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> {
  bool _busy = false;

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final file = await widget.pick();
      if (file == null) return;
      // Không đọc tệp quá lớn vào bộ nhớ.
      if (await file.length() > maxGpxBytes) {
        throw const GpxException(GpxProblem.tooLarge);
      }
      final track = await _read(await file.readAsBytes());
      if (!mounted) return;
      final sport = track.sport ?? await _askSport();
      if (sport == null || !mounted) return;
      final id = await AppScope.of(context).store.import(track, sport);
      if (!mounted) return;
      if (id == null) {
        tell(context, 'Buổi này đã có trong Nhật ký.');
      } else {
        Navigator.push(context, DetailScreen.route(id)).ignore();
      }
    } on GpxException catch (error) {
      if (mounted) {
        tell(context, switch (error.problem) {
          GpxProblem.tooLarge => 'Tệp lớn hơn 20 MB nên không nhập được.',
          GpxProblem.unreadable => 'Tệp này không phải GPX hoặc đã bị hỏng.',
          GpxProblem.noTrack => 'Tệp này không có đường chạy nào.',
          GpxProblem.noTime =>
            'Tệp này không ghi thời gian nên không tính được pace.',
        });
      }
    } on Object {
      if (mounted) tell(context, 'Chưa nhập được. Bạn thử lại nhé.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tách riêng để hàm gửi sang isolate không kéo theo cả State.
  static Future<GpxTrack> _read(Uint8List bytes) =>
      Isolate.run(() => readGpx(bytes));

  Future<Sport?> _askSport() => showDialog<Sport>(
    context: context,
    builder: (context) {
      final colors = TrienColors.of(context);
      return SimpleDialog(
        backgroundColor: colors.surface,
        title: Text(
          'Buổi này là môn gì?',
          style: TrienText.outingName.copyWith(color: colors.ink),
        ),
        children: [
          for (final sport in Sport.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, sport),
              child: Row(
                children: [
                  SportBadge(sport: sport, size: 32),
                  const SizedBox(width: 12),
                  Text(
                    sport.label,
                    style: TrienText.rowTitle.copyWith(color: colors.ink),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final theme = AppScope.of(context).theme;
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
                'Dữ liệu',
                style: TrienText.screenTitle.copyWith(color: colors.ink),
              ),
            ),
            _Section(
              title: 'Nhập buổi tập',
              text:
                  'Lấy buổi tập từ app khác bằng tệp GPX. '
                  'Muốn xuất một buổi, hãy mở chi tiết của buổi đó.',
              child: PrimaryButton(
                label: _busy ? 'Đang nhập' : 'Chọn tệp GPX',
                icon: Icons.file_open_rounded,
                onPressed: _busy ? null : _import,
              ),
            ),
            const SizedBox(height: TrienSpace.cardGap),
            _Section(
              title: 'Giao diện',
              child: ListenableBuilder(
                listenable: theme,
                builder: (context, _) => SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: .system, label: Text('Theo máy')),
                    ButtonSegment(value: .light, label: Text('Sáng')),
                    ButtonSegment(value: .dark, label: Text('Tối')),
                  ],
                  selected: {theme.mode},
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: colors.ink,
                    selectedForegroundColor: colors.canvas,
                    selectedBackgroundColor: colors.ink,
                    side: BorderSide(color: colors.hairline),
                  ),
                  onSelectionChanged: (modes) => theme.setMode(modes.single),
                ),
              ),
            ),
            const SizedBox(height: TrienSpace.cardGap),
            _Section(
              title: 'Nơi lưu',
              text:
                  'Mọi buổi tập chỉ nằm trên máy này. Gỡ app là mất, nên hãy '
                  'xuất GPX những buổi bạn muốn giữ.',
              child: QuietButton(
                label: 'Giấy phép mã nguồn mở',
                onPressed: () =>
                    showLicensePage(context: context, applicationName: 'Triền'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.text});

  final String title;
  final String? text;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: TrienText.rowTitle.copyWith(color: colors.ink)),
          if (text case final text?) ...[
            const SizedBox(height: 6),
            Text(
              text,
              style: TrienText.caption.copyWith(
                color: colors.secondary,
                fontSize: 14,
              ),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
