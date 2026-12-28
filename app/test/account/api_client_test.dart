import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:trien/account/api_client.dart';

import '../support/fake_api.dart';

void main() {
  late FakeApi server;
  late ApiClient api;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    server = FakeApi();
    api = server.client();
    await api.setSession(server.newSession());
  });

  Future<Map<String, dynamic>?> me() => api.send('GET', '/me');

  test('nhiều yêu cầu cùng hết token chỉ đổi token một lần', () async {
    server.validAccess.clear();
    final answers = await Future.wait([me(), me(), me()]);
    expect(answers.every((answer) => answer!['id'] == 'an'), isTrue);
    expect(server.log.where((line) => line == 'POST /auth/refresh').length, 1);
    final reopened = server.client();
    await reopened.restoreSession();
    expect(reopened.session!.refreshToken, api.session!.refreshToken);
  });

  test('chỉ kết thúc phiên khi máy chủ nói vậy', () async {
    var expired = 0;
    api.onSessionExpired = () => expired++;
    server.validAccess.clear();
    server.before = (request) async => request.url.path.endsWith('refresh')
        ? http.Response('Bad gateway', 502)
        : null;
    await expectLater(me(), throwsA(isA<ApiException>()));
    expect(api.session, isNotNull);

    server.before = null;
    server.validRefresh.clear();
    await expectLater(me(), throwsA(isA<SessionExpired>()));
    expect(api.session, isNull);
    expect(expired, 1);
  });

  test('đăng xuất lúc đang đổi token thì phiên không sống lại', () async {
    server.validAccess.clear();
    server.before = (request) async {
      if (request.url.path.endsWith('refresh')) await api.setSession(null);
      return null;
    };
    await expectLater(me(), throwsA(isA<SessionExpired>()));
    final reopened = server.client();
    await reopened.restoreSession();
    expect(reopened.session, isNull);
  });

  test('không bao giờ gửi lại yêu cầu với danh nghĩa người khác', () async {
    server.validAccess.clear();
    server.before = (request) async {
      server.before = null;
      await api.setSession(server.newSession('binh'));
      return FakeApi.error(401, 'unauthorized');
    };
    await expectLater(me(), throwsA(isA<SessionExpired>()));
    expect(server.log, ['GET /me']);
    expect(api.session!.user.id, 'binh');
  });

  test('mất mạng và máy chủ chậm báo cùng một lỗi', () async {
    server.offline = true;
    await expectLater(me(), throwsA(isA<NetworkFailure>()));
    server.offline = false;
    server.before = (_) async {
      await Future<void>.delayed(const Duration(seconds: 1));
      return null;
    };
    final impatient = server.client(timeout: const Duration(milliseconds: 20));
    await impatient.setSession(api.session);
    await expectLater(
      impatient.send('GET', '/me'),
      throwsA(isA<NetworkFailure>()),
    );
  });

  test('phiên lưu bị hỏng thì coi như chưa đăng nhập', () async {
    FlutterSecureStorage.setMockInitialValues({'session': 'hỏng'});
    final reopened = server.client();
    await reopened.restoreSession();
    expect(reopened.session, isNull);
  });

  test('nén nội dung khi được yêu cầu', () async {
    http.Request? sent;
    server.before = (request) async {
      sent = request;
      return null;
    };
    await api.send(
      'PATCH',
      '/me',
      body: {'displayName': 'Đê sông Hồng'},
      compress: true,
    );
    expect(sent!.headers['content-encoding'], 'gzip');
    expect(server.names['an'], 'Đê sông Hồng');
  });
}
