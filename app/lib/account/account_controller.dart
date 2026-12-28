import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database.dart';
import '../recording/recording_controller.dart';
import 'api_client.dart';
import 'workspace.dart';

enum AccountState {
  /// Bản app không có máy chủ.
  unavailable,
  guest,
  signedIn,

  /// Phiên đã hết; buổi tập của tài khoản vẫn ở trên máy này.
  needsLogin,
}

/// Đổi tài khoản lúc này sẽ đóng database đang ghi.
class RecordingInProgress implements Exception {
  const RecordingInProgress();
}

/// Máy này còn buổi tập của tài khoản khác; phải đăng xuất tài khoản đó trước.
class OtherAccount implements Exception {
  const OtherAccount();
}

/// Tài khoản đang dùng và dữ liệu đi kèm. Phiên hết hạn không đóng database,
/// nên buổi đang ghi không bị ảnh hưởng.
class AccountController extends ChangeNotifier {
  AccountController(
    this._preferences,
    this._api, {
    required this._open,
    this._deleteDatabase = AppDatabase.deleteFor,
  }) {
    _api?.onSessionExpired = notifyListeners;
  }

  static const _key = 'account';

  final SharedPreferences _preferences;
  final ApiClient? _api;
  final Future<Workspace> Function(AccountUser? user) _open;
  final Future<void> Function(String userId) _deleteDatabase;

  late Workspace _workspace;
  AccountUser? _user;
  int _guestActivities = 0;
  bool _askAboutGuest = false;

  Workspace get workspace => _workspace;
  AccountUser? get user => _user;

  /// Số buổi ghi khi chưa đăng nhập, còn nằm ngoài tài khoản này.
  int get guestActivities => _guestActivities;

  /// `true` đúng một lần sau khi đăng nhập, nếu có buổi của khách.
  bool takeGuestQuestion() {
    final ask = _askAboutGuest && _guestActivities > 0;
    _askAboutGuest = false;
    return ask;
  }

  AccountState get state {
    final api = _api;
    if (api == null) return AccountState.unavailable;
    if (_user == null) return AccountState.guest;
    return api.session == null
        ? AccountState.needsLogin
        : AccountState.signedIn;
  }

  /// Gọi một lần khi mở app.
  Future<void> restore() async {
    if (_api case final api?) {
      await api.restoreSession();
      _user = _savedUser() ?? api.session?.user;
      if (api.session?.user.id != _user?.id) await api.setSession(null);
    }
    _workspace = await _open(_user);
    await _countGuestActivities();
    _workspace.sync?.start();
  }

  Future<void> moveGuestActivities() async {
    final guest = await _open(null);
    try {
      await guest.store.moveInto(_workspace.store);
    } finally {
      await guest.close();
      await _countGuestActivities();
      notifyListeners();
    }
  }

  Future<void> _countGuestActivities() async {
    _guestActivities = 0;
    if (_user == null) return;
    final guest = await _open(null);
    try {
      _guestActivities = await guest.store.finishedCount();
    } finally {
      await guest.close();
    }
  }

  Future<void> register({
    required String email,
    required String password,
    required String displayName,
  }) => _post('register', {
    'email': email,
    'password': password,
    'displayName': displayName,
  });

  Future<void> resendCode(String email) =>
      _post('resend-code', {'email': email});

  Future<void> sendPasswordReset(String email) =>
      _post('forgot-password', {'email': email});

  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
  }) => _post('reset-password', {
    'email': email,
    'code': code,
    'password': password,
  });

  Future<void> verifyEmail({
    required String email,
    required String password,
    required String code,
  }) => _startSession('verify-email', {
    'email': email,
    'password': password,
    'code': code,
  });

  Future<void> signIn({required String email, required String password}) =>
      _startSession('login', {'email': email, 'password': password});

  /// Không cần mạng. Còn buổi chưa tải lên thì giữ tệp cho lần đăng nhập sau.
  Future<void> signOut() async {
    _refuseWhileRecording();
    final session = _api!.session;
    await _leave(keepFile: await _workspace.store.unsentCount() > 0);
    if (session != null) _revoke(session);
  }

  Future<void> rename(String displayName) async {
    final json = await _api!.send(
      'PATCH',
      '/me',
      body: {'displayName': displayName},
    );
    await _remember(AccountUser.fromJson(json!));
    notifyListeners();
  }

  Future<void> deleteAccount(String password) async {
    _refuseWhileRecording();
    await _api!.send('DELETE', '/me', body: {'password': password});
    await _leave(keepFile: false);
  }

  Future<Map<String, dynamic>?> _post(
    String action,
    Map<String, dynamic> body,
  ) => _api!.request('POST', '/auth/$action', body: body);

  Future<void> _startSession(String action, Map<String, dynamic> body) async {
    _refuseWhileRecording();
    final session = Session.fromJson((await _post(action, body))!);
    final current = _user;
    try {
      if (current != null) {
        if (current.id != session.user.id) throw const OtherAccount();
        await _api!.setSession(session);
        await _remember(session.user);
        notifyListeners();
        unawaited(_workspace.sync?.sync());
        return;
      }
      // Người dùng có thể đã bắt đầu ghi trong lúc chờ máy chủ.
      _refuseWhileRecording();
      final next = await _open(session.user);
      try {
        await _api!.setSession(session);
        await _remember(session.user);
      } on Object {
        await next.close();
        rethrow;
      }
      _askAboutGuest = true;
      await _switchTo(next);
    } on Object {
      if (!identical(_api!.session, session)) _revoke(session);
      rethrow;
    }
  }

  Future<void> _leave({required bool keepFile}) async {
    final user = _user!;
    await _api!.setSession(null);
    await _preferences.remove(_key);
    _user = null;
    await _switchTo(await _open(null));
    if (!keepFile) await _deleteDatabase(user.id);
  }

  Future<void> _switchTo(Workspace next) async {
    await _countGuestActivities();
    final old = _workspace;
    _workspace = next;
    next.sync?.start();
    // Màn hình thôi đọc dữ liệu trước khi database đóng.
    notifyListeners();
    await old.close();
  }

  Future<void> _remember(AccountUser user) async {
    await _preferences.setString(_key, jsonEncode(user.toJson()));
    _user = user;
  }

  AccountUser? _savedUser() {
    final saved = _preferences.getString(_key);
    return saved == null
        ? null
        : AccountUser.fromJson(jsonDecode(saved) as Map<String, dynamic>);
  }

  void _refuseWhileRecording() {
    if (_workspace.recording.phase != RecordingPhase.idle) {
      throw const RecordingInProgress();
    }
  }

  /// Báo máy chủ hủy phiên nếu được; không bắt người dùng chờ.
  void _revoke(Session session) => unawaited(
    _post('logout', {
      'refreshToken': session.refreshToken,
    }).then<void>((_) {}, onError: (_) {}),
  );
}
