import 'package:flutter_test/flutter_test.dart';
import 'package:lamina/firebase_config.dart';

final valid = (
  apiKey: 'AIza${'a' * 35}',
  appId: '1:1234567890:web:0a1b2c',
  projectId: 'lamina-test',
);

void main() {
  test('accepts web app settings and derives the sender', () {
    expect(requireFirebaseSettings(valid), valid);
    expect(senderId(valid.appId), '1234567890');
  });

  test('rejects missing and malformed settings by name', () {
    for (final (name, settings) in [
      ('API_KEY', (apiKey: '', appId: valid.appId, projectId: 'lamina-test')),
      ('APP_ID', (apiKey: valid.apiKey, appId: 'x', projectId: 'lamina-test')),
      (
        'PROJECT_ID',
        (apiKey: valid.apiKey, appId: valid.appId, projectId: 'a/b'),
      ),
    ]) {
      expect(
        () => requireFirebaseSettings(settings),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('FIREBASE_$name'),
          ),
        ),
      );
    }
  });
}
