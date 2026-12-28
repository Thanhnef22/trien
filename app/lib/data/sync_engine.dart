import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../account/api_client.dart';
import 'activity_store.dart';
import 'database.dart';

enum SyncState {
  /// Lần đồng bộ gần nhất thành công, hoặc chưa thử lần nào.
  synced,
  syncing,

  /// Không tới được máy chủ hoặc chờ đăng nhập lại.
  waiting,

  /// Máy chủ trả lời lỗi; đang chờ thử lại.
  failed,
}

/// Đường đi có thể nặng vài MB, cần chờ lâu hơn trên mạng chậm.
const _trackTimeout = Duration(seconds: 60);

FetchTrack fetchTrackFrom(ApiClient api) =>
    (id) async => (await api.send(
      'GET',
      '/activities/$id/track',
      timeout: _trackTimeout,
    ))!;

/// Gửi hàng đợi rồi nhận thay đổi mới. Mỗi lúc chỉ chạy một lượt.
class SyncEngine {
  SyncEngine(
    this._db,
    this._api, {
    this.firstRetry = const Duration(seconds: 2),
  }) : _store = ActivityStore(_db);

  static const _longestRetry = Duration(seconds: 60);

  final AppDatabase _db;
  final ApiClient _api;
  final ActivityStore _store;
  final Duration firstRetry;
  final ValueNotifier<SyncState> _state = ValueNotifier(SyncState.synced);

  StreamSubscription<void>? _outbox;
  Future<void>? _running;
  Timer? _retry;
  int _failures = 0;
  bool _again = false;
  bool _stopped = false;

  ValueListenable<SyncState> get state => _state;

  /// Đồng bộ ngay và mỗi khi có thay đổi mới.
  void start() {
    _outbox = _db
        .tableUpdates(
          TableUpdateQuery.onTable(_db.outbox, limitUpdateKind: .insert),
        )
        .listen((_) => sync());
    unawaited(sync());
  }

  /// Nếu đang chạy thì chạy thêm một lượt sau đó, để không bỏ sót thay đổi vừa
  /// ghi. Không bao giờ ném lỗi: kết quả nằm ở [state].
  Future<void> sync() {
    if (_stopped) return Future.value();
    _again = true;
    return _running ??= _run();
  }

  void stop() {
    _stopped = true;
    _retry?.cancel();
    unawaited(_outbox?.cancel());
  }

  Future<void> _run() async {
    // Nhường một nhịp để `_running` được gán trước khi `finally` có thể chạy.
    await null;
    _retry?.cancel();
    _state.value = SyncState.syncing;
    try {
      while (_again) {
        _again = false;
        await _push();
        await _pull();
      }
      _failures = 0;
      _state.value = SyncState.synced;
    } on SessionExpired {
      // Đăng nhập lại thì đồng bộ tiếp; hàng đợi còn nguyên trong tệp.
      _state.value = SyncState.waiting;
    } on Object catch (error) {
      if (_stopped) return;
      _state.value = error is NetworkFailure
          ? SyncState.waiting
          : SyncState.failed;
      final wait = firstRetry * pow(2, min(_failures++, 5)).toInt();
      _retry = Timer(wait < _longestRetry ? wait : _longestRetry, sync);
    } finally {
      _running = null;
    }
  }

  /// Sau mỗi lần chờ mạng: dừng nếu người dùng đã đăng xuất.
  void _ensureActive() {
    if (_stopped) throw const SessionExpired();
  }

  Future<void> _push() async {
    while (true) {
      _ensureActive();
      final change =
          await (_db.select(_db.outbox)
                ..orderBy([(row) => OrderingTerm.asc(row.seq)])
                ..limit(1))
              .getSingleOrNull();
      if (change == null) return;
      Map<String, dynamic>? saved;
      try {
        saved = await _send(change);
      } on ApiException catch (error) {
        if (!_isRejection(error)) rethrow;
        _ensureActive();
        await _reject(change, error);
        continue;
      }
      _ensureActive();
      await _db.transaction(() async {
        await _done(change);
        if (saved != null) await _store.applyRecord(saved);
      });
    }
  }

  Future<Map<String, dynamic>?> _send(OutboxRow change) async {
    final id = change.activityId;
    final path = '/activities/$id';
    if (change.kind == ChangeKind.delete) return _api.send('DELETE', path);
    final activity = await _store.find(id);
    // Vừa bị xóa, hoặc máy chủ chưa từng nhận buổi này.
    if (activity == null || activity.uploadError != null) return null;
    return switch (change.kind) {
      ChangeKind.rename => _api.send(
        'PATCH',
        path,
        body: {'name': activity.name},
      ),
      ChangeKind.rank => _api.send(
        'PATCH',
        path,
        body: {'ranked': activity.ranked},
      ),
      _ => _api.send(
        'PUT',
        path,
        body: {
          'sport': activity.sport.name,
          'name': activity.name,
          'ascentM': activity.ascentM,
          'imported': activity.imported,
          'ranked': activity.ranked,
          ...await _store.trackJson(id),
        },
        compress: true,
        timeout: _trackTimeout,
      ),
    };
  }

  Future<void> _done(OutboxRow change) =>
      (_db.delete(_db.outbox)..where((row) => row.seq.equals(change.seq))).go();

  Future<void> _reject(OutboxRow change, ApiException error) =>
      _db.transaction(() async {
        await _done(change);
        if (error.body['current'] case final Map<String, dynamic> current) {
          await _store.applyRecord(current);
        } else if (change.kind == ChangeKind.create) {
          await _store.markRejected(change.activityId, error.code);
        }
      });

  Future<void> _pull() async {
    while (true) {
      final since =
          await _db
              .select(_db.syncCursor)
              .map((row) => row.revision)
              .getSingleOrNull() ??
          0;
      final page = (await _api.send('GET', '/sync?since=$since'))!;
      _ensureActive();
      await _db.transaction(() async {
        for (final record in page['activities'] as List) {
          await _store.applyRecord(record as Map<String, dynamic>);
        }
        await _db
            .into(_db.syncCursor)
            .insertOnConflictUpdate(
              SyncCursorRow(id: 0, revision: page['revision'] as int),
            );
      });
      if (page['hasMore'] != true) return;
    }
  }
}

/// Máy chủ từ chối rõ ràng. Phản hồi lạ, như trang lỗi của proxy, không tính:
/// thay đổi phải được giữ lại để gửi sau.
bool _isRejection(ApiException error) => const {
  'validation_failed',
  'payload_too_large',
  'not_found',
  'record_deleted',
  'imported_not_rankable',
}.contains(error.code);
