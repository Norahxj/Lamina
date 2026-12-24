import 'dart:io';

import 'package:lamina/api_config.dart';

Future<void> main() async {
  final String base;
  try {
    base = requireProductionApiBase(Platform.environment['API_BASE_URL']);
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
    ],
    runInShell: Platform.isWindows,
    mode: ProcessStartMode.inheritStdio,
  );
  exitCode = await flutter.exitCode;
}
