import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trien/account/account_controller.dart';
import 'package:trien/account/api_client.dart';
import 'package:trien/account/workspace.dart';
import 'package:trien/app/options.dart';
import 'package:trien/data/database.dart';
import 'package:trien/recording/recording_controller.dart';
import 'package:trien/track/track_point.dart';

import '../support/activities.dart';
import '../support/fake_api.dart';
import '../support/fake_source.dart';

void main() {
  late FakeApi server;
  late ApiClient client;
  late Directory folder;
  late AccountController account;

  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<AccountController> open(ApiClient? api) async {
    final preferences = await SharedPreferences.getInstance();
    final controller = AccountController(
      preferences,
      api,
      open: (user) => Workspace.open(
        user: user,
        api: api,
        source: FakeSource(),
        options: Options(preferences),
        folder: folder,
      ),
      deleteDatabase: (id) => AppDatabase.deleteFor(id, folder: folder),
    );
    await controller.restore();
    return controller;
  }

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    folder = await Directory.systemTemp.createTemp('trien');
    server = FakeApi();
    client = server.client();
    account = await open(client);
  });
  tearDown(() async {
    await account.workspace.close();
    await folder.delete(recursive: true);
  });

  Future<void> signIn([String id = 'an']) =>
      account.signIn(email: '$id@example.com', password: password);
  Future<List<String>> names() async => [
    for (final activity in await account.workspace.store.watchFinished().first)
      activity.name,
  ];
  Future<void> save(String name) => saveRun(
    account.workspace.store,
    start: DateTime(2026, 11, 29, 8),
    name: name,
  );
  bool exists(String id) => File('${folder.path}/trien_$id.db').existsSync();

  test('khách không gọi mạng lần nào', () async {
    expect(account.state, AccountState.guest);
    final recording = account.workspace.recording;
    await recording.start(Sport.run);
    await recording.finish();
    expect(server.log, isEmpty);
  });

  test('đăng nhập chuyển sang database riêng, đăng xuất về lại buổi của '
      'khách', () async {
    await save('Của khách');
    await signIn();
    expect(account.state, AccountState.signedIn);
    expect(account.user!.displayName, 'Nguyễn An');
    expect(await names(), isEmpty);
    await save('Của An');

    await account.signOut();
    expect(account.state, AccountState.guest);
    expect(account.user, isNull);
    expect(await names(), ['Của khách']);
  });

  test('đang ghi thì không cho đăng nhập', () async {
    await account.workspace.recording.start(Sport.run);
    await expectLater(signIn(), throwsA(isA<RecordingInProgress>()));
    expect(server.log, isEmpty);
    expect(account.state, AccountState.guest);
  });

  test('đang ghi thì không cho đăng xuất, xóa tài khoản', () async {
    await signIn();
    await account.workspace.recording.start(Sport.run);
    await expectLater(account.signOut(), throwsA(isA<RecordingInProgress>()));
    await expectLater(
      account.deleteAccount(password),
      throwsA(isA<RecordingInProgress>()),
    );
    expect(account.state, AccountState.signedIn);
    expect(server.log, isNot(contains('DELETE /me')));
  });

  test('bắt đầu ghi trong lúc chờ đăng nhập thì giữ buổi đang ghi', () async {
    server.before = (_) async {
      server.before = null;
      await account.workspace.recording.start(Sport.run);
      return null;
    };
    await expectLater(signIn(), throwsA(isA<RecordingInProgress>()));
    expect(account.state, AccountState.guest);
    expect(client.session, isNull);
    expect(account.workspace.recording.phase, RecordingPhase.recording);
  });

  test('phiên hết hạn khi đang ghi: giữ database, buổi ghi tiếp', () async {
    await signIn();
    final workspace = account.workspace;
    var notified = 0;
    account.addListener(() => notified++);
    await workspace.recording.start(Sport.run);
    server.endSession();
    await expectLater(
      client.send('GET', '/me'),
      throwsA(isA<SessionExpired>()),
    );
    expect(notified, 1);
    expect(account.state, AccountState.needsLogin);
    expect(account.workspace, same(workspace));
    expect(workspace.recording.phase, RecordingPhase.recording);
    await workspace.recording.finish();
    expect(await workspace.store.unsentCount(), 1);
  });

  test(
    'mở lại app khi mất khóa Keystore: vẫn thấy buổi của tài khoản',
    () async {
      await signIn();
      await save('Của An');
      await account.workspace.close();

      FlutterSecureStorage.setMockInitialValues({});
      account = await open(server.client());
      expect(account.state, AccountState.needsLogin);
      expect(account.user!.email, 'an@example.com');
      expect(await names(), ['Của An']);

      await signIn();
      expect(account.state, AccountState.signedIn);
      expect(await names(), ['Của An']);
    },
  );

  test('mở lại app thì vẫn đăng nhập', () async {
    await signIn();
    await account.workspace.close();
    account = await open(server.client());
    expect(account.state, AccountState.signedIn);
  });

  test('needsLogin mà đăng nhập tài khoản khác thì bị từ chối', () async {
    await signIn();
    server.endSession();
    await client.send('GET', '/me').then((_) {}, onError: (_) {});
    await expectLater(signIn('binh'), throwsA(isA<OtherAccount>()));
    expect(account.state, AccountState.needsLogin);
    expect(account.user!.id, 'an');
    expect(exists('binh'), isFalse);
  });

  test('đăng xuất: hết việc chờ gửi thì xóa tệp, còn thì giữ tệp', () async {
    await signIn();
    // Tệp chỉ được tạo khi đọc lần đầu.
    expect(await names(), isEmpty);
    expect(exists('an'), isTrue);
    await account.signOut();
    expect(exists('an'), isFalse);

    await signIn();
    server.offline = true;
    await save('Chưa gửi');
    await account.signOut();
    expect(exists('an'), isTrue);
    server.offline = false;
    await signIn();
    expect(await names(), ['Chưa gửi']);
  });

  test('đăng xuất được khi mất mạng', () async {
    await signIn();
    server.offline = true;
    await account.signOut();
    expect(account.state, AccountState.guest);
    expect(client.session, isNull);
  });

  test('xóa tài khoản xóa tệp trên máy, sai mật khẩu thì không', () async {
    await signIn();
    await save('Chưa gửi');
    await expectLater(
      account.deleteAccount('sai'),
      throwsA(isA<ApiException>()),
    );
    expect(account.state, AccountState.signedIn);
    await account.deleteAccount(password);
    expect(account.state, AccountState.guest);
    expect(exists('an'), isFalse);
  });

  test('đổi tên hiển thị được nhớ sau khi mở lại', () async {
    await signIn();
    await account.rename('An Triền');
    expect(account.user!.displayName, 'An Triền');
    await account.workspace.close();
    account = await open(server.client());
    expect(account.user!.displayName, 'An Triền');
  });

  test('đăng nhập xong thì hỏi chuyển buổi của khách, chuyển được', () async {
    await save('Của khách');
    await signIn();
    expect(account.guestActivities, 1);
    expect(account.takeGuestQuestion(), isTrue);
    expect(account.takeGuestQuestion(), isFalse);

    // Để sau: mở lại app vẫn chuyển được, nhưng không hỏi lại.
    await account.workspace.close();
    account = await open(server.client());
    expect(account.guestActivities, 1);
    expect(account.takeGuestQuestion(), isFalse);
    await account.moveGuestActivities();
    expect(account.guestActivities, 0);
    expect(await names(), ['Của khách']);
    await account.signOut();
    expect(await names(), isEmpty);
  });

  test('đăng nhập lại thì gửi tiếp buổi còn chờ', () async {
    await signIn();
    server.endSession();
    await save('Còn chờ');
    await account.workspace.sync!.sync();
    expect(account.state, AccountState.needsLogin);
    expect(server.activities, isEmpty);
    await signIn();
    await account.workspace.sync!.sync();
    expect(server.activities, hasLength(1));
  });

  test('bản không có máy chủ chỉ có khách', () async {
    await account.workspace.close();
    account = await open(null);
    expect(account.state, AccountState.unavailable);
    expect(account.workspace.store.synced, isFalse);
  });
}
