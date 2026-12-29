import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../account/account_controller.dart';
import '../account/account_errors.dart';
import '../app/app_scope.dart';
import '../app/options.dart';
import '../app/theme.dart';
import '../app/voice.dart';
import '../data/sync_engine.dart';
import '../track/gpx.dart';
import '../track/track_point.dart';
import '../widgets/controls.dart';
import '../widgets/option_switch.dart';
import '../widgets/sky.dart';
import '../widgets/sport.dart';
import 'account/account_form.dart';
import 'account/login_screen.dart';
import 'account/register_screen.dart';
import 'detail_screen.dart';

typedef PickFile = Future<XFile?> Function();

/// Không lọc đuôi tệp: Android không biết loại GPX nên sẽ ẩn mất tệp.
Future<XFile?> pickFile() => openFile();

/// Tài khoản, nhập GPX và chọn giao diện sáng tối.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    this.pick = pickFile,
    this.voice = const Voice(),
    super.key,
  });

  final PickFile pick;
  final Voice voice;

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const Scaffold(body: SettingsScreen()));

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  late final Future<bool> _canSpeak = widget.voice.available();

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
    final AppScope(:theme, :account) = AppScope.of(context);
    final guest = account.user == null;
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
              child: Row(
                children: [
                  if (Navigator.canPop(context)) ...[
                    RoundButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Quay lại',
                      onPressed: () => Navigator.maybePop(context),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      'Cài đặt',
                      style: TrienText.screenTitle.copyWith(color: colors.ink),
                    ),
                  ),
                ],
              ),
            ),
            if (account.state != AccountState.unavailable) ...[
              ListenableBuilder(
                listenable: account,
                builder: (context, _) => _Account(account),
              ),
              const SizedBox(height: TrienSpace.cardGap),
            ],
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
              title: 'Khi đang tập',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const OptionSwitch(Option.kmVoice, label: 'Đọc mỗi km'),
                  if (!guest) ...[
                    const OptionSwitch(
                      Option.race,
                      label: 'Đua với kỷ lục của mình',
                    ),
                    const OptionSwitch(
                      Option.raceVoice,
                      label: 'Đọc trong lúc đua',
                    ),
                  ],
                  FutureBuilder(
                    future: _canSpeak,
                    builder: (context, canSpeak) => canSpeak.data ?? true
                        ? const SizedBox.shrink()
                        : Text(
                            'Máy này chưa có giọng đọc tiếng Việt nên chỉ hiện '
                            'chữ. Bạn có thể cài giọng trong phần Chuyển văn '
                            'bản thành giọng nói của máy.',
                            style: TrienText.caption.copyWith(
                              color: colors.secondary,
                              fontSize: 14,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TrienSpace.cardGap),
            const _Section(
              title: 'Bản đồ',
              text:
                  'Ảnh bản đồ tải từ OpenGIS.VN. Khi bật, máy chủ của họ biết '
                  'khu vực bạn xem.',
              child: OptionSwitch(Option.map, label: 'Hiện bản đồ'),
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
              title: guest ? 'Nơi lưu' : 'Về Triền',
              text: guest
                  ? 'Mọi buổi tập chỉ nằm trên máy này. Gỡ app là mất, nên hãy '
                        'xuất GPX những buổi bạn muốn giữ.'
                  : null,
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

class _Account extends StatelessWidget {
  const _Account(this.account);

  final AccountController account;

  Future<void> _do(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      if (context.mounted) tell(context, accountError(error));
    }
  }

  Future<void> _rename(BuildContext context) async {
    final name = await askText(
      context,
      title: 'Đổi tên hiển thị',
      label: 'Tên hiển thị',
      yes: 'Lưu tên',
      initial: account.user!.displayName,
      maxLength: maxDisplayNameLength,
    );
    if (name != null) await account.rename(name);
  }

  Future<void> _signOut(BuildContext context) async {
    final unsent = await account.workspace.store.unsentCount();
    if (unsent > 0) {
      if (!context.mounted) return;
      final yes = await ask(
        context,
        title: 'Đăng xuất?',
        message:
            'Còn $unsent buổi chưa tải lên. Chúng được giữ trên máy này và sẽ '
            'gửi khi bạn đăng nhập lại.',
        yes: 'Đăng xuất',
        no: 'Ở lại',
      );
      if (yes != true) return;
    }
    await account.signOut();
  }

  Future<void> _delete(BuildContext context) async {
    final password = await askPassword(
      context,
      title: 'Xóa tài khoản?',
      message:
          'Mọi buổi tập và thành tích của bạn sẽ bị xóa hẳn. Đoạn đường bạn đã '
          'tạo vẫn còn, nhưng không còn tên bạn.',
      yes: 'Xóa hẳn',
    );
    if (password != null) await account.deleteAccount(password);
  }

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    ).ignore();
    final user = account.user;
    if (user == null) {
      return _Section(
        title: 'Tài khoản',
        text:
            'Không bắt buộc. Có tài khoản thì buổi tập được sao lưu và dùng '
            'được trên nhiều máy.',
        child: Column(
          children: [
            PrimaryButton(
              label: 'Đăng nhập',
              onPressed: () => open(const LoginScreen()),
            ),
            const SizedBox(height: 6),
            QuietButton(
              label: 'Tạo tài khoản',
              onPressed: () => open(const RegisterScreen()),
            ),
          ],
        ),
      );
    }
    final expired = account.state == AccountState.needsLogin;
    return _Section(
      title: user.displayName,
      text: user.email,
      child: Column(
        children: [
          if (expired) ...[
            Text(
              'Phiên đăng nhập đã hết. Buổi tập vẫn còn trên máy này.',
              style: TrienText.body.copyWith(
                color: TrienColors.of(context).ink,
              ),
            ),
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'Đăng nhập lại',
              onPressed: () => open(const LoginScreen()),
            ),
            const SizedBox(height: 6),
          ] else ...[
            ValueListenableBuilder(
              valueListenable: account.workspace.sync!.state,
              builder: (context, state, _) => Semantics(
                liveRegion: true,
                child: Text(
                  switch (state) {
                    SyncState.synced => 'Đã đồng bộ',
                    SyncState.syncing => 'Đang đồng bộ',
                    SyncState.waiting =>
                      'Chưa có mạng. App sẽ tự thử lại, buổi tập vẫn an toàn '
                          'trên máy.',
                    SyncState.failed =>
                      'Máy chủ đang gặp sự cố. App sẽ tự thử lại.',
                  },
                  style: TrienText.body.copyWith(
                    color: TrienColors.of(context).ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            QuietButton(
              label: 'Đồng bộ ngay',
              onPressed: account.workspace.sync!.sync,
            ),
            if (account.guestActivities > 0)
              QuietButton(
                label:
                    'Chuyển ${account.guestActivities} buổi trên máy vào tài '
                    'khoản',
                onPressed: () => _do(context, account.moveGuestActivities),
              ),
            QuietButton(
              label: 'Đổi tên hiển thị',
              onPressed: () => _do(context, () => _rename(context)),
            ),
          ],
          QuietButton(
            label: 'Đăng xuất',
            onPressed: () => _do(context, () => _signOut(context)),
          ),
          if (!expired)
            QuietButton(
              label: 'Xóa tài khoản',
              danger: true,
              onPressed: () => _do(context, () => _delete(context)),
            ),
        ],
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
