import 'dart:io';

import 'package:lamina/api_config.dart';
import 'package:lamina/firebase_config.dart';

Future<void> main() async {
  final environment = Platform.environment;
  final String base;
  final FirebaseSettings firebase;
  try {
    base = requireProductionApiBase(environment['API_BASE_URL']);
    firebase = requireFirebaseSettings((
      apiKey: environment['FIREBASE_API_KEY'] ?? '',
      appId: environment['FIREBASE_APP_ID'] ?? '',
      projectId: environment['FIREBASE_PROJECT_ID'] ?? '',
    ));
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
    return;
  }

  final flutter = await Process.start(
    'flutter',
    [
      'build',
      'web',
      '--release',
      '--no-pub',
      '--no-web-resources-cdn',
      '--dart-define=API_BASE_URL=$base',
      '--dart-define=FIREBASE_API_KEY=${firebase.apiKey}',
      '--dart-define=FIREBASE_APP_ID=${firebase.appId}',
      '--dart-define=FIREBASE_PROJECT_ID=${firebase.projectId}',
    ],
    runInShell: Platform.isWindows,
    mode: ProcessStartMode.inheritStdio,
  );
  exitCode = await flutter.exitCode;
}
