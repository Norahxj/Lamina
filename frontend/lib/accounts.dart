import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import 'firebase_config.dart';

typedef Account = ({String email, bool verified});

enum AccountError {
  wrongCredentials,
  emailInUse,
  invalidEmail,
  weakPassword,
  tooManyAttempts,
  offline,
  unknown,
}

class AccountFailure implements Exception {
  const AccountFailure(this.error);
  final AccountError error;
}

abstract interface class Accounts {
  Stream<Account?> changes();
  Future<void> signIn(String email, String password);
  Future<void> create(String email, String password);
  Future<void> sendVerification(String language);
  Future<void> sendPasswordReset(String email, String language);
  Future<bool> refresh();
  Future<void> signOut();
  Future<String?> token();
}

AccountError accountError(String code) => switch (code) {
  'invalid-credential' ||
  'invalid-login-credentials' ||
  'wrong-password' ||
  'user-not-found' ||
  'user-disabled' => AccountError.wrongCredentials,
  'email-already-in-use' => AccountError.emailInUse,
  'invalid-email' => AccountError.invalidEmail,
  'weak-password' ||
  'password-does-not-meet-requirements' => AccountError.weakPassword,
  'too-many-requests' || 'quota-exceeded' => AccountError.tooManyAttempts,
  'network-request-failed' => AccountError.offline,
  _ => AccountError.unknown,
};

class FirebaseAccounts implements Accounts {
  FirebaseAccounts(this.settings);
  final FirebaseSettings settings;

  FirebaseAuth get _auth => FirebaseAuth.instance;

  @override
  Stream<Account?> changes() async* {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: settings.apiKey,
          appId: settings.appId,
          messagingSenderId: senderId(settings.appId),
          projectId: settings.projectId,
          authDomain: '${settings.projectId}.firebaseapp.com',
        ),
      );
    }
    yield* _auth.userChanges().asyncMap(_account);
  }

  Future<Account?> _account(User? user) async {
    if (user == null) return null;
    if (user.emailVerified) {
      final current = await user.getIdTokenResult();
      if (current.claims?['email_verified'] != true) {
        await user.getIdToken(true);
      }
    }
    return (email: user.email ?? '', verified: user.emailVerified);
  }

  Future<void> _attempt(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (failure) {
      throw AccountFailure(accountError(failure.code));
    }
  }

  @override
  Future<void> signIn(String email, String password) => _attempt(
    () => _auth.signInWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> create(String email, String password) => _attempt(
    () =>
        _auth.createUserWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> sendVerification(String language) => _attempt(() async {
    await _auth.setLanguageCode(language);
    await _auth.currentUser?.sendEmailVerification();
  });

  @override
  Future<void> sendPasswordReset(String email, String language) =>
      _attempt(() async {
        await _auth.setLanguageCode(language);
        try {
          await _auth.sendPasswordResetEmail(email: email);
        } on FirebaseAuthException catch (failure) {
          if (failure.code != 'user-not-found') rethrow;
        }
      });

  @override
  Future<bool> refresh() async {
    await _attempt(() async => _auth.currentUser?.reload());
    return _auth.currentUser?.emailVerified ?? false;
  }

  @override
  Future<void> signOut() => _attempt(_auth.signOut);

  @override
  Future<String?> token() async => _auth.currentUser?.getIdToken();
}

class SignedClient extends http.BaseClient {
  SignedClient(this.inner, this.accounts);
  final http.Client inner;
  final Accounts accounts;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.scheme == 'https') {
      final token = await accounts.token();
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
    }
    return inner.send(request);
  }

  @override
  void close() => inner.close();
}
