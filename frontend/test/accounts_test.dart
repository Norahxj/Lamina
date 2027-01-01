import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamina/account_form.dart';
import 'package:lamina/accounts.dart';
import 'package:lamina/components.dart';
import 'package:lamina/main.dart';

class FakeAccounts implements Accounts {
  final controller = StreamController<Account?>.broadcast();
  final calls = <String>[];
  AccountError? failure;
  bool confirmed = false;
  Completer<void>? pause;
  String? idToken = 'token';

  Future<void> record(String call) async {
    calls.add(call);
    await pause?.future;
    if (failure case final AccountError error) throw AccountFailure(error);
  }

  @override
  Stream<Account?> changes() => controller.stream;

  @override
  Future<void> signIn(String email, String password) async {
    await record('signIn $email $password');
    controller.add((email: email, verified: true));
  }

  @override
  Future<void> create(String email, String password) async {
    await record('create $email $password');
    controller.add((email: email, verified: false));
  }

  @override
  Future<void> sendVerification(String language) => record('verify $language');

  @override
  Future<void> sendPasswordReset(String email, String language) =>
      record('reset $email $language');

  @override
  Future<bool> refresh() async {
    await record('refresh');
    if (confirmed) controller.add((email: 'new@example.com', verified: true));
    return confirmed;
  }

  @override
  Future<void> signOut() async {
    await record('signOut');
    controller.add(null);
  }

  @override
  Future<String?> token() async => idToken;
}

void main() {
  late FakeAccounts accounts;
  late int previews;
  setUp(() => accounts = FakeAccounts());

  Future<void> open(WidgetTester tester, {Account? account}) async {
    previews = 0;
    await tester.pumpWidget(
      Lamina(
        accounts: accounts,
        load: (_) async {
          previews++;
          return [];
        },
      ),
    );
    accounts.controller.add(account);
    await tester.pumpAndSettle();
  }

  final email = find.byType(TextFormField).at(0);
  final password = find.byType(TextFormField).at(1);
  Finder button(String label) => find.widgetWithText(FilledButton, label);

  bool hasFocus(WidgetTester tester, Finder field) => tester
      .widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      )
      .focusNode
      .hasFocus;

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('a returning person signs in and out', (tester) async {
    await open(tester);
    expect(find.byType(PlantSearch), findsNothing);

    await tester.enterText(email, ' name@example.com ');
    await tester.enterText(password, 'secret pass');
    await tap(tester, button('تسجيل الدخول'));
    expect(accounts.calls, ['signIn name@example.com secret pass']);
    expect(find.byType(PlantSearch), findsOneWidget);

    await tap(tester, find.byTooltip('الحساب'));
    expect(find.text('name@example.com'), findsOneWidget);
    await tap(tester, find.text('تسجيل الخروج'));
    expect(find.byType(PlantSearch), findsNothing);
    expect(button('تسجيل الدخول'), findsOneWidget);
    expect(previews, 1);
  });

  testWidgets('invalid input is explained and never sent', (tester) async {
    await open(tester);
    await tester.enterText(email, 'name@');
    expect(find.textContaining('اكتب بريدًا'), findsNothing);
    await tap(tester, button('تسجيل الدخول'));
    expect(find.textContaining('اكتب بريدًا'), findsOneWidget);
    expect(find.text('اكتب كلمة المرور.'), findsOneWidget);
    expect(hasFocus(tester, email), isTrue);

    await tester.enterText(email, 'name@example.com');
    await tester.pumpAndSettle();
    expect(find.textContaining('اكتب بريدًا'), findsNothing);
    await tap(tester, button('تسجيل الدخول'));
    expect(hasFocus(tester, password), isTrue);
    expect(accounts.calls, isEmpty);
  });

  testWidgets('a failed sign-in keeps the form and explains why', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(email, 'name@example.com');
    await tester.enterText(password, 'wrong');
    for (final (error, message) in [
      (AccountError.wrongCredentials, 'غير صحيحة'),
      (AccountError.tooManyAttempts, 'محاولات كثيرة'),
      (AccountError.offline, 'تعذّر الاتصال'),
    ]) {
      accounts.failure = error;
      await tap(tester, button('تسجيل الدخول'));
      expect(find.textContaining(message), findsOneWidget);
    }
    expect(find.text('name@example.com'), findsOneWidget);
  });

  testWidgets('a new account must confirm its email', (tester) async {
    await open(tester);
    await tap(tester, find.widgetWithText(TextButton, 'إنشاء حساب'));
    await tester.enterText(email, 'new@example.com');
    await tester.enterText(password, 'short');
    await tap(tester, button('إنشاء حساب'));
    expect(accounts.calls, isEmpty);

    await tester.enterText(password, 'long enough');
    await tap(tester, button('إنشاء حساب'));
    expect(accounts.calls, ['create new@example.com long enough', 'verify ar']);
    expect(find.textContaining('أرسلنا الرابط'), findsOneWidget);
    expect(find.byType(PlantSearch), findsNothing);

    await tap(tester, button('أكّدت بريدي'));
    expect(find.textContaining('لم يتأكد البريد بعد'), findsOneWidget);

    accounts.confirmed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(PlantSearch), findsOneWidget);
  });

  testWidgets('an email that has an account leads to sign-in', (tester) async {
    await open(tester);
    await tap(tester, find.widgetWithText(TextButton, 'إنشاء حساب'));
    await tester.enterText(email, 'name@example.com');
    await tester.enterText(password, 'long enough');
    accounts.failure = AccountError.emailInUse;
    await tap(tester, button('إنشاء حساب'));
    await tap(
      tester,
      find.descendant(
        of: find.byType(AccountNotice),
        matching: find.text('تسجيل الدخول'),
      ),
    );
    expect(button('تسجيل الدخول'), findsOneWidget);
    expect(find.text('name@example.com'), findsOneWidget);
  });

  testWidgets('a slow sign-in is sent once and keeps keyboard focus', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(email, 'name@example.com');
    await tester.enterText(password, 'secret pass');
    accounts.pause = Completer<void>();
    final submit = button('تسجيل الدخول');
    Focus.of(tester.element(find.text('تسجيل الدخول').last)).requestFocus();
    await tester.pump();
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    await tester.tap(submit);
    await tester.pump();
    expect(accounts.calls, hasLength(1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      Focus.of(tester.element(find.text('تسجيل الدخول').last)).hasFocus,
      isTrue,
    );
    accounts.pause!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(PlantSearch), findsOneWidget);
  });

  testWidgets('an unconfirmed account can request a link or leave', (
    tester,
  ) async {
    await open(tester, account: (email: 'new@example.com', verified: false));
    expect(accounts.calls, isEmpty);
    await tap(tester, find.text('إرسال رابط جديد'));
    expect(accounts.calls, ['verify ar']);
    await tap(tester, find.text('استخدام بريد آخر'));
    expect(button('تسجيل الدخول'), findsOneWidget);
  });

  testWidgets('password reset keeps the email and the chosen language', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(email, 'name@example.com');
    await tap(tester, find.byTooltip('English'));
    await tap(tester, find.text('Forgot your password?'));
    await tester.showKeyboard(email);
    Focus.of(tester.element(find.text('Send link'))).requestFocus();
    await tap(tester, button('Send link'));
    expect(hasFocus(tester, email), isFalse);
    expect(accounts.calls, ['reset name@example.com en']);
    expect(find.textContaining('If this email has an account'), findsOneWidget);
    await tap(tester, find.text('Send again'));
    expect(accounts.calls, hasLength(2));
    await tap(tester, button('Sign in'));
    expect(find.text('name@example.com'), findsOneWidget);
    await tap(tester, find.text('Forgot your password?'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(button('Sign in'), findsOneWidget);
  });

  testWidgets('a failed start offers a retry', (tester) async {
    await tester.pumpWidget(Lamina(accounts: accounts, load: (_) async => []));
    accounts.controller.addError(Exception('blocked'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Panel)).height, lessThan(300));
    await tap(tester, find.text('إعادة المحاولة'));
    accounts.controller.add(null);
    await tester.pumpAndSettle();
    expect(button('تسجيل الدخول'), findsOneWidget);
  });

  testWidgets('every account screen fits narrow screens with large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    for (final label in ['إنشاء حساب', 'نسيت كلمة المرور؟']) {
      await tap(tester, find.widgetWithText(TextButton, label));
      expect(tester.takeException(), isNull);
      await tap(tester, find.byType(BackButton));
    }
    accounts.controller.add((email: 'new@example.com', verified: false));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sign-in page stays still when the keyboard opens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(414, 852);
    addTearDown(tester.view.reset);
    await open(tester);
    final title = find.text('تسجيل الدخول').first;
    List<double> places() => [
      for (final part in [title, email, password]) tester.getTopLeft(part).dy,
    ];
    final before = places();
    for (final field in [email, password]) {
      await tester.tap(field);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 364);
      await tester.pumpAndSettle();
      expect(places(), before);
      expect(tester.getBottomLeft(field).dy, lessThan(852 - 364));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
    }
  });

  for (final (size, keyboard, textScale) in const [
    (Size(375, 647), 300.0, 1.0),
    (Size(320, 548), 260.0, 2.0),
  ]) {
    testWidgets('the keyboard never covers a focused field at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      final keyboardTop = size.height - keyboard;
      for (final field in [email, password]) {
        await tap(tester, field);
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(field).dy, lessThan(keyboardTop));
      }
      await tester.ensureVisible(button('تسجيل الدخول'));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -1000),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(button('تسجيل الدخول')).dy,
        lessThan(keyboardTop),
      );
    });
  }

  test('Firebase codes map to messages a person can act on', () {
    expect(accountError('user-not-found'), AccountError.wrongCredentials);
    expect(accountError('invalid-credential'), AccountError.wrongCredentials);
    expect(accountError('email-already-in-use'), AccountError.emailInUse);
    expect(accountError('something-new'), AccountError.unknown);
  });

  test('the token is sent over HTTPS only', () async {
    final sent = <String?>[];
    final client = SignedClient(
      MockClient((request) async {
        sent.add(request.headers['Authorization']);
        return http.Response('', 200);
      }),
      accounts,
    );
    await client.get(Uri.parse('https://lamina.example.org/api/plants/'));
    await client.get(Uri.parse('http://127.0.0.1:8001/plants/'));
    accounts.idToken = null;
    await client.get(Uri.parse('https://lamina.example.org/api/plants/'));
    expect(sent, ['Bearer token', null, null]);
  });
}
