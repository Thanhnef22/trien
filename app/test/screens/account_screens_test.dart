import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/account/account_controller.dart';
import 'package:trien/app/shell.dart';
import 'package:trien/screens/account/login_screen.dart';
import 'package:trien/screens/account/register_screen.dart';
import 'package:trien/screens/account/reset_password_screen.dart';
import 'package:trien/screens/account/verify_email_screen.dart';
import 'package:trien/track/track_point.dart';

import '../support/activities.dart';
import '../support/fake_api.dart';
import '../support/harness.dart';

extension on Harness {
  Future<void> type(String label, String text) async {
    await tester.enterText(find.widgetWithText(TextFormField, label), text);
    await tester.pump();
  }

  Future<void> press(String label) async {
    final button = find.widgetWithText(FilledButton, label);
    await tester.ensureVisible(button);
    await tap(button);
  }

  Future<void> signIn({
    String email = 'an@example.com',
    String secret = password,
  }) async {
    await type('Email', email);
    await type('Mật khẩu', secret);
    await press('Đăng nhập');
  }
}

void main() {
  appTest('đăng ký, nhập mã, vào app', (tester, app) async {
    await app.open();
    await app.tap(find.byTooltip('Cài đặt'));
    await app.tap(find.text('Tạo tài khoản'));
    expect(
      find.text('Tên này hiện trên bảng xếp hạng. Không cần dùng tên thật.'),
      findsOneWidget,
    );
    await app.type('Tên hiển thị', '  Gió Đê ');
    await app.type('Email', 'lan@example.com');
    await app.type('Mật khẩu', password);
    await app.press('Tạo tài khoản');
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(find.textContaining('lan@example.com'), findsOneWidget);

    await app.type('Mã 6 số', '000000');
    await app.press('Xác minh');
    expect(find.textContaining('Mã không đúng'), findsOneWidget);
    await app.type('Mã 6 số', '123456');
    // Phím xong trên bàn phím, không cần bấm nút.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await app.settle();
    expect(app.account.state, AccountState.signedIn);
    expect(app.account.user!.displayName, 'Gió Đê');
    expect(find.byType(Shell), findsOneWidget);
    expect(find.byType(VerifyEmailScreen), findsNothing);
  });

  appTest('ô nhập sai thì báo tại ô, không gọi mạng', (tester, app) async {
    await app.open(home: const RegisterScreen());
    await app.type('Tên hiển thị', 'a' * 41);
    await app.type('Email', 'khong-phai-email');
    await app.type('Mật khẩu', 'ngan');
    await app.press('Tạo tài khoản');
    expect(find.text('Tên tối đa 40 ký tự.'), findsOneWidget);
    expect(find.text('Email không hợp lệ.'), findsOneWidget);
    expect(find.text('Mật khẩu cần ít nhất 8 ký tự.'), findsOneWidget);
    expect(app.server.log, isEmpty);
  });

  appTest('sai mật khẩu, mất mạng, quá nhiều lần: mỗi lỗi một câu', (
    tester,
    app,
  ) async {
    await app.open(home: const LoginScreen());
    await app.signIn(secret: 'sai-mat-khau');
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
    app.server.offline = true;
    await app.signIn();
    expect(find.textContaining('Không có mạng'), findsOneWidget);
    app.server
      ..offline = false
      ..before = (_) async => FakeApi.error(429, 'too_many_requests');
    await app.signIn();
    expect(find.textContaining('15 phút'), findsOneWidget);
    expect(app.account.state, AccountState.guest);
  });

  appTest('đăng nhập khi đang ghi thì nói rõ', (tester, app) async {
    await app.recording.start(Sport.run);
    await app.open(home: const LoginScreen());
    await app.signIn();
    expect(find.textContaining('kết thúc buổi đang ghi'), findsOneWidget);
    await app.recording.discard();
  });

  appTest('đăng nhập khi chưa xác minh thì mở màn nhập mã', (
    tester,
    app,
  ) async {
    await app.open(home: const LoginScreen());
    await app.signIn(email: 'moi@example.com');
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(app.server.log, contains('POST /auth/resend-code'));
  });

  appTest('quên mật khẩu: xin mã, đặt mật khẩu mới', (tester, app) async {
    await app.open(home: const LoginScreen());
    await app.tap(find.text('Quên mật khẩu?'));
    await app.type('Email', 'an@example.com');
    await app.press('Gửi mã');
    await app.type('Mã 6 số', '123456');
    await app.type('Mật khẩu mới', 'mat-khau-moi');
    await app.press('Đổi mật khẩu');
    expect(find.byType(ResetPasswordScreen), findsNothing);
    expect(find.textContaining('Đã đổi mật khẩu'), findsOneWidget);
    expect(app.server.log, [
      'POST /auth/forgot-password',
      'POST /auth/reset-password',
    ]);
  });

  appTest('phiên hết hạn thì đăng nhập lại từ Cài đặt', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await app.open();
    await app.tap(find.byTooltip('Cài đặt'));
    app.server.endSession();
    await app.account.rename('Tên khác').then((_) {}, onError: (_) {});
    await app.settle();
    expect(find.textContaining('Phiên đăng nhập đã hết'), findsOneWidget);
    await app.tap(find.text('Đăng nhập lại'));
    await app.signIn();
    expect(app.account.state, AccountState.signedIn);
    expect(find.byType(LoginScreen), findsNothing);
  });

  Future<void> signInWithGuestRun(Harness app) async {
    await saveRun(app.store, start: DateTime(2026, 11, 29, 8), name: 'Dốc cầu');
    await app.open();
    await app.tap(find.byTooltip('Cài đặt'));
    await app.tap(find.text('Đăng nhập'));
    await app.signIn();
    expect(find.text('Chuyển 1 buổi trên máy vào tài khoản?'), findsOneWidget);
  }

  appTest('sau đăng nhập hỏi chuyển buổi của khách: chuyển', (
    tester,
    app,
  ) async {
    await signInWithGuestRun(app);
    await app.tap(find.text('Chuyển'));
    expect(find.text('Dốc cầu'), findsOneWidget);
    expect(app.server.activities, hasLength(1));
    expect(app.account.guestActivities, 0);
  });

  appTest('để sau thì chuyển được từ Cài đặt', (tester, app) async {
    await signInWithGuestRun(app);
    await app.tap(find.text('Để sau'));
    expect(find.text('Dốc cầu'), findsNothing);
    await app.tap(find.byTooltip('Cài đặt'));
    final move = find.text('Chuyển 1 buổi trên máy vào tài khoản');
    await app.tap(move);
    expect(app.server.activities, hasLength(1));
    expect(move, findsNothing);
  });

  const account = (email: 'an@example.com', password: password);
  for (final (name, screen) in [
    ('đăng nhập', const LoginScreen()),
    ('đăng ký', const RegisterScreen()),
    ('nhập mã', const VerifyEmailScreen(account)),
    ('đặt lại mật khẩu', const ResetPasswordScreen()),
  ]) {
    appTest('$name không tràn ở màn nhỏ, chữ to', size: const Size(360, 640), (
      tester,
      app,
    ) async {
      await app.open(home: screen, textScale: 1.3);
      expect(tester.takeException(), isNull);
      for (final button in tester.widgetList<TextButton>(
        find.byType(TextButton),
      )) {
        expect(
          tester.getSize(find.byWidget(button)).height,
          greaterThanOrEqualTo(48),
        );
      }
    });
  }
}
