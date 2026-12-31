import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _fonts = {
  'Plex': [
    'ibmplexsansarabic-IBMPlexSansArabic-Regular.ttf',
    'ibmplexsansarabic-IBMPlexSansArabic-SemiBold.ttf',
  ],
  'Inter': ['inter-Inter-Latin.ttf'],
  'Alexandria': ['alexandria-Alexandria-Bold.ttf'],
};

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final MapEntry(key: family, value: files) in _fonts.entries) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load('assets/fonts/$file'));
    }
    await loader.load();
  }
  await testMain();
}
