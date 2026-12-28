import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trien/account/api_client.dart';

const password = 'mat-khau-cua-an';

/// Cùng quy tắc với API thật, đủ để test app.
class FakeApi {
  final log = <String>[];

  /// Tên hiển thị theo id. `moi` chưa xác minh email.
  final names = {'an': 'Nguyễn An', 'binh': 'Trần Bình'};
  bool offline = false;
  int tokens = 0;
  final validAccess = <String>{};
  final validRefresh = <String>{};

  /// Chạy trước khi xử lý; trả về phản hồi để thay cho máy chủ.
  Future<http.Response?> Function(http.Request request)? before;

  ApiClient client({Duration timeout = const Duration(seconds: 2)}) =>
      ApiClient(
        'http://api.test',
        client: MockClient(_handle),
        timeout: timeout,
      );

  Session newSession([String id = 'an']) {
    final access = 'access-${++tokens}', refresh = 'refresh-$tokens';
    validAccess.add(access);
    validRefresh.add(refresh);
    return Session(
      accessToken: access,
      refreshToken: refresh,
      user: AccountUser(
        id: id,
        email: '$id@example.com',
        displayName: names[id] ?? 'Người mới',
      ),
    );
  }

  /// Phiên bị hủy từ máy khác, như khi đổi mật khẩu.
  void endSession() {
    validAccess.clear();
    validRefresh.clear();
  }

  Future<http.Response> _handle(http.Request request) async {
    if (offline) throw const SocketException('offline');
    log.add('${request.method} ${request.url.path.substring(3)}');
    return await before?.call(request) ?? _answer(request);
  }

  http.Response _answer(http.Request request) {
    final path = request.url.pathSegments.skip(1).toList();
    final bytes = request.headers['content-encoding'] == 'gzip'
        ? gzip.decode(request.bodyBytes)
        : request.bodyBytes;
    final body = bytes.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    if (path.first == 'auth') return _auth(path[1], body);
    final token = request.headers['authorization']?.substring(7);
    if (!validAccess.contains(token)) return error(401, 'unauthorized');
    return _me(request.method, body);
  }

  http.Response _me(String method, Map<String, dynamic> body) {
    if (method == 'PATCH') names['an'] = body['displayName'] as String;
    if (method != 'DELETE') return json(newSession().user.toJson());
    return body['password'] == password
        ? http.Response('', 204)
        : error(403, 'wrong_password');
  }

  http.Response _auth(String action, Map<String, dynamic> body) {
    final id = (body['email'] as String?)?.split('@').first ?? 'an';
    switch (action) {
      case 'register':
        names[id] = body['displayName'] as String;
        return http.Response('', 204);
      case 'refresh':
        if (!validRefresh.remove(body['refreshToken'])) {
          return error(401, 'session_expired');
        }
        return json(newSession().toJson());
      case 'login':
        if (body['password'] != password) {
          return error(401, 'invalid_credentials');
        }
        return id == 'moi'
            ? error(403, 'email_not_verified')
            : json(newSession(id).toJson());
      case 'verify-email':
        return body['code'] == '123456' && body['password'] == password
            ? json(newSession(id).toJson())
            : error(400, 'invalid_code');
      case 'reset-password' when body['code'] != '123456':
        return error(400, 'invalid_code');
      default:
        return http.Response('', 204);
    }
  }

  static http.Response json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  static http.Response error(int status, String code) =>
      json({'code': code, 'message': code}, status);
}
