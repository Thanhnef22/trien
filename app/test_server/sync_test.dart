import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:trien/account/api_client.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';
import 'package:trien/data/sync_engine.dart';
import 'package:trien/segments/segment_api.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';
import 'package:uuid/uuid.dart';

/// Hai điện thoại và máy chủ thật, không cần máy ảo:
///   cd backend; docker compose --profile full up -d --wait
///   cd app; flutter test test_server
const _server = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://localhost:3001',
);
const _mailpit = 'http://localhost:8026/api/v1';
const _password = 'mat-khau-thu-nghiem';

/// Mạng của một điện thoại: tắt được, và có thể mất phản hồi giữa chừng.
class _Network extends http.BaseClient {
  final _real = IOClient();
  bool offline = false;

  /// Máy chủ nhận được, nhưng app không nghe thấy trả lời.
  bool loseReplies = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw const SocketException('mất mạng');
    final response = await _real.send(request);
    if (!loseReplies) return response;
    await response.stream.drain<void>();
    throw const SocketException('mất phản hồi');
  }
}

/// Một điện thoại đã đăng nhập, đúng các lớp app dùng, chỉ không có màn hình.
class _Phone {
  _Phone._(this.api, this.network);

  final ApiClient api;
  final _Network network;
  final database = AppDatabase(NativeDatabase.memory());
  late final store = ActivityStore(
    database,
    synced: true,
    fetchTrack: fetchTrackFrom(api),
  );
  late var sync = SyncEngine(database, api);
  late final segments = SegmentApi(api);

  static Future<_Phone> signUp(String name) async {
    final network = _Network();
    final api = ApiClient(_server, client: network);
    final email = '${const Uuid().v4()}@example.com';
    await api.request(
      'POST',
      '/auth/register',
      body: {'email': email, 'password': _password, 'displayName': name},
    );
    final session = await api.request(
      'POST',
      '/auth/verify-email',
      body: {
        'email': email,
        'password': _password,
        'code': await _codeFor(email),
      },
    );
    await api.setSession(Session.fromJson(session!));
    final phone = _Phone._(api, network);
    addTearDown(phone.close);
    return phone;
  }

  static Future<String> _codeFor(String email) async {
    for (var i = 0; i < 50; i++) {
      final found = await http.get(
        Uri.parse('$_mailpit/search?query=${Uri.encodeComponent('to:$email')}'),
      );
      final messages = (jsonDecode(found.body) as Map)['messages'] as List;
      if (messages.isNotEmpty) {
        final id = (messages.first as Map)['ID'];
        final mail = await http.get(Uri.parse('$_mailpit/message/$id'));
        final text = (jsonDecode(mail.body) as Map)['Text'] as String;
        return RegExp(r'\b\d{6}\b').firstMatch(text)!.group(0)!;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw StateError('Không thấy thư gửi tới tài khoản thử');
  }

  /// Ghi như lúc chạy thật, không phải nhập GPX.
  Future<String> record(List<TrackPoint> points, {double speed = 1}) async {
    final start = points.first.time;
    DateTime at(TrackPoint point) =>
        start.add(point.time.difference(start) * (1 / speed));
    final id = await store.start(Sport.run, start);
    await database.transaction(() async {
      for (final point in points) {
        await store.addPoint(
          id,
          TrackPoint(
            lat: point.lat,
            lng: point.lng,
            altitude: point.altitude,
            accuracy: 5,
            time: at(point),
          ),
        );
      }
    });
    await store.finish(id, at(points.last));
    return id;
  }

  /// Như buộc dừng app rồi mở lại: chỉ database còn giữ được.
  void restart() {
    sync.stop();
    sync = SyncEngine(database, api);
  }

  Future<List<String>> idsOnServer() async => [
    for (final record
        in (await api.send('GET', '/sync?since=0'))!['activities'] as List)
      (record as Map)['id'] as String,
  ];

  Future<void> close() async {
    sync.stop();
    if (api.session != null) {
      await api.send('DELETE', '/me', body: {'password': _password});
    }
    await database.close();
  }
}

/// Hỏi lại cho tới khi máy chủ làm xong việc ở nền.
Future<T> _until<T>(
  Future<T> Function() read,
  bool Function(T value) done,
) async {
  for (var i = 0; i < 100; i++) {
    final value = await read();
    if (done(value)) return value;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  throw StateError('Máy chủ không làm xong trong 10 giây');
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  // Thư mục này nằm ngoài test/ để CI không cần máy chủ.
  // ignore: invalid_use_of_visible_for_testing_member
  FlutterSecureStorage.setMockInitialValues({});
  final ridge = readGpx(File('tool/sample_ridge.gpx').readAsBytesSync()).points;

  test('hai người chạy cùng đoạn thấy đúng hạng của nhau', () async {
    final a = await _Phone.signUp('Người A');
    final b = await _Phone.signUp('Người B');

    final runA = await a.record(ridge);
    await a.store.setRanked(runA, true);
    await a.sync.sync();
    expect(a.sync.state.value, SyncState.synced);
    final created = await a.segments.create(
      id: const Uuid().v4(),
      activityId: runA,
      name: 'Sống núi mẫu',
      fromM: 1000,
      toM: 2000,
    );
    expect(created.canDelete, isTrue);

    // B chạy nhanh gấp đôi, sau khi đoạn đã có.
    final runB = await b.record(ridge, speed: 2);
    await b.store.setRanked(runB, true);
    await b.sync.sync();
    final efforts = await _until(
      () => b.segments.effortsOf(runB),
      (it) => it.status == EffortStatus.done,
    );
    expect(efforts.efforts.map((it) => it.segmentId), contains(created.id));

    for (final phone in [a, b]) {
      final segment = await _until(
        () => phone.segments.read(created.id),
        (it) => !it.matching && it.leaderboard.length == 2,
      );
      expect(segment.leaderboard.map((it) => it.name), ['Người B', 'Người A']);
      expect(segment.leaderboard.map((it) => it.place), [1, 2]);
      final [first, second] = segment.leaderboard;
      expect(
        second.elapsed.inSeconds / first.elapsed.inSeconds,
        closeTo(2, 0.1),
      );
      expect(segment.me!.place, phone == b ? 1 : 2);
      expect(segment.myEfforts.single.activityId, phone == b ? runB : runA);
    }
    final near = await b.segments.near(
      created.points[0].lat,
      created.points[0].lng,
    );
    expect(near.map((it) => it.id), contains(created.id));

    // B tắt xếp hạng thì biến mất khỏi bảng của A.
    await b.store.setRanked(runB, false);
    await b.sync.sync();
    final alone = await a.segments.read(created.id);
    expect(alone.leaderboard.map((it) => it.name), ['Người A']);

    // A xóa tài khoản: đoạn còn, tên A và thành tích của A mất.
    await a.api.send('DELETE', '/me', body: {'password': _password});
    await a.api.setSession(null);
    final orphan = await b.segments.read(created.id);
    expect(orphan.creatorName, isNull);
    expect(orphan.leaderboard, isEmpty);
  });

  test('ghi khi mất mạng, có mạng lại thì tự tải lên', () async {
    final phone = await _Phone.signUp('Người C');
    phone.sync = SyncEngine(
      phone.database,
      phone.api,
      firstRetry: const Duration(milliseconds: 100),
    )..start();
    phone.network.offline = true;
    final id = await phone.record(ridge);
    await _until(
      () async => phone.sync.state.value,
      (it) => it == SyncState.waiting,
    );
    expect(await phone.store.unsentCount(), 1);
    phone.network.offline = false;
    await _until(phone.store.unsentCount, (count) => count == 0);
    expect(await phone.idsOnServer(), [id]);
  });

  test('app bị dừng khi đang tải lên: gửi lại vẫn chỉ có một bản', () async {
    final phone = await _Phone.signUp('Người D');
    final id = await phone.record(ridge);
    phone.network.loseReplies = true;
    await phone.sync.sync();
    expect(phone.sync.state.value, SyncState.waiting);
    expect(await phone.store.unsentCount(), 1);
    phone.network.loseReplies = false;
    expect(await phone.idsOnServer(), [id]);
    phone.restart();
    await phone.sync.sync();
    expect(phone.sync.state.value, SyncState.synced);
    expect(await phone.store.unsentCount(), 0);
    expect(await phone.idsOnServer(), [id]);
  });
}
