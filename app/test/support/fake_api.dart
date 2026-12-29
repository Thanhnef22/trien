import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trien/account/api_client.dart';

const password = 'mat-khau-cua-an';

/// Cùng quy tắc với API thật, đủ để test app.
class FakeApi {
  final log = <String>[];

  /// Vị trí app gửi lên khi tìm đoạn đường.
  String? near;

  /// Tên hiển thị theo id. `moi` chưa xác minh email.
  final names = {'an': 'Nguyễn An', 'binh': 'Trần Bình'};
  bool offline = false;
  int tokens = 0;

  /// Buổi tập trên máy chủ, gồm cả dấu xóa, và đường đi của chúng.
  final activities = <String, Map<String, dynamic>>{};
  final tracks = <String, Map<String, dynamic>>{};

  /// Đoạn đường theo id, và thành tích theo id buổi tập.
  final segments = <String, Map<String, dynamic>>{};
  final efforts = <String, List<Map<String, dynamic>>>{};
  String effortStatus = 'done';

  /// Kỷ lục của người đang đăng nhập.
  var records = <Map<String, dynamic>>[];

  int _revision = 0;
  String? _rejectNextPut;
  bool _loseNextResponse = false;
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

  void rejectNextPut(String code) => _rejectNextPut = code;

  /// Máy chủ làm xong nhưng app không nhận được trả lời.
  void loseNextResponse() => _loseNextResponse = true;

  /// Phiên bị hủy từ máy khác, như khi đổi mật khẩu.
  void endSession() {
    validAccess.clear();
    validRefresh.clear();
  }

  Future<http.Response> _handle(http.Request request) async {
    if (offline) throw const SocketException('offline');
    log.add('${request.method} ${request.url.path.substring(3)}');
    if (await before?.call(request) case final response?) return response;
    final response = _answer(request);
    if (_loseNextResponse) {
      _loseNextResponse = false;
      throw const SocketException('lost');
    }
    return response;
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
    return switch (path) {
      ['sync'] => _sync(int.parse(request.url.queryParameters['since']!)),
      ['activities', final id] => _activity(request.method, id, body),
      ['activities', final id, 'track'] =>
        tracks[id] == null ? error(404, 'not_found') : json(tracks[id]!),
      ['activities', final id, 'efforts'] => json({
        'status': activities[id]!['ranked'] == true ? effortStatus : 'off',
        'efforts': efforts[id] ?? const <Object>[],
      }),
      ['segments'] when request.method == 'GET' => _near(request.url),
      ['segments', 'records'] => json({'records': records}),
      ['segments', final id] when segments[id] == null => error(
        404,
        'not_found',
      ),
      ['segments', final id] when request.method == 'DELETE' => () {
        segments.remove(id);
        return http.Response('', 204);
      }(),
      ['segments', final id] => json(segments[id]!),
      ['segments'] when request.method == 'POST' => json(
        segments[body['id'] as String] ??= segment(
          id: body['id'] as String,
          name: body['name'] as String,
          lengthM: (body['toM'] as num) - (body['fromM'] as num),
        ),
        201,
      ),
      _ => _me(request.method, body),
    };
  }

  http.Response _near(Uri url) {
    near = url.queryParameters['near'];
    return json({
      'segments': [
        for (final segment in segments.values)
          {
            for (final key in ['id', 'name', 'sport', 'lengthM'])
              key: segment[key],
            'startLat': (segment['points'] as List).first[0],
            'startLng': (segment['points'] as List).first[1],
          },
      ],
    });
  }

  /// Một đoạn thẳng về hướng bắc từ [startLat], như máy chủ trả về.
  static Map<String, dynamic> segment({
    String id = 'doan-1',
    String name = 'Dốc cầu',
    num lengthM = 600,
    double startLat = 21,
  }) => {
    'id': id,
    'name': name,
    'sport': 'run',
    'lengthM': lengthM,
    'points': [
      for (var i = 0; i <= lengthM / 10; i++)
        [startLat + i * 10 / 111194.9266, 105.8, 10 + i % 20],
    ],
    'creatorName': 'Nguyễn An',
    'canDelete': true,
    'matching': false,
    'leaderboard': <Object>[],
    'me': null,
    'myEfforts': <Object>[],
  };

  http.Response _sync(int since) {
    final changed =
        activities.values
            .where((activity) => activity['revision'] as int > since)
            .toList()
          ..sort((a, b) => (a['revision'] as int) - (b['revision'] as int));
    return json({
      'activities': changed.take(2).toList(),
      'revision': changed.isEmpty
          ? since
          : changed.take(2).last['revision'] as int,
      'hasMore': changed.length > 2,
    });
  }

  http.Response _activity(String method, String id, Map<String, dynamic> body) {
    final current = activities[id];
    if (current?['deletedAt'] != null) {
      return method == 'DELETE'
          ? http.Response('', 204)
          : json({'code': 'record_deleted', 'current': current}, 409);
    }
    if (method == 'PUT') {
      if (_rejectNextPut case final code?) {
        _rejectNextPut = null;
        return error(400, code);
      }
      if (current != null) return json(current);
      final legs = (body['legs'] as List).cast<List<dynamic>>();
      String time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(
        ms! as int,
        isUtc: true,
      ).toIso8601String();
      tracks[id] = {'legs': legs, 'points': body['points']};
      return json(
        activities[id] = {
          'id': id,
          for (final key in ['sport', 'name', 'ascentM', 'imported', 'ranked'])
            key: body[key],
          'startedAt': time(legs.first[0]),
          'endedAt': time(legs.last[1]),
          'distanceM': 1234.5,
          'movingMs': 300000,
          'revision': ++_revision,
          'deletedAt': null,
        },
      );
    }
    if (current == null) return error(404, 'not_found');
    current['revision'] = ++_revision;
    if (method == 'PATCH') return json(current..addAll(body));
    current['deletedAt'] = '2026-12-01T00:00:00.000Z';
    tracks.remove(id);
    return http.Response('', 204);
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
