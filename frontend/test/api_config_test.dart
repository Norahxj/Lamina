import 'package:flutter_test/flutter_test.dart';
import 'package:lamina/api_config.dart';

void main() {
  test('production accepts HTTPS DNS endpoints and optional path prefixes', () {
    for (final url in [
      'https://lamina-beta.lamina-n.workers.dev/api',
      'https://api.example.org',
      'https://beta-api.example.org:8443/api/v1/',
    ]) {
      expect(requireProductionApiBase(url), url);
    }
  });

  test('rejects missing, local, non-HTTPS and malformed release endpoints', () {
    for (final url in [
      null,
      '',
      'http://api.example.org',
      'https://localhost',
      'https://App.Localhost:443',
      'https://localhost.',
      'https://127.0.0.1',
      'https://127.1',
      'https://2130706433',
      'https://[::1]',
      'https://[::ffff:127.0.0.1]',
      'https://0x7f.0.0.1',
      'https://',
      'https://user:private@api.example.org',
      'https://api.example.org?key=private',
      'https://api.example.org/#fragment',
      'https://api..example.org',
      'https://-api.example.org',
      'https://api.example.org:65536',
      'https://api.example.org:0',
      'https://example.org/../api',
      'https://example.org/path with spaces',
      'https://example.org\\@localhost',
      'https://example.org\n',
    ]) {
      expect(() => requireProductionApiBase(url), throwsFormatException);
    }
  });
}
