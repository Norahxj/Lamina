// Shared by the release build tool and the app. Keep this file pure Dart.
const bool _release = bool.fromEnvironment('dart.vm.product');
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: _release ? '' : 'http://127.0.0.1:8001',
);

// Hosted deployments use a DNS name, optionally a port and a path prefix.
// Restrict the raw input before Uri can normalize invalid characters or hosts.
final _httpsBase = RegExp(
  r'^https://([a-z0-9.-]+)(?::([0-9]{1,5}))?((?:/[a-z0-9._~-]+)*/?)$',
  caseSensitive: false,
);
final _label = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');

String requireProductionApiBase(String? value) {
  // Never echo the supplied URL. A misconfigured value might contain secrets.
  const invalid = FormatException(
    'API_BASE_URL must be an HTTPS URL with a non-local DNS hostname.',
  );
  if (value == null || value.trim() != value) throw invalid;
  final match = _httpsBase.firstMatch(value);
  if (match == null) throw invalid;

  final host = match[1]!.toLowerCase();
  final labels = host.split('.');
  final port = int.parse(match[2] ?? '443');
  if (host.length > 253 ||
      labels.length < 2 ||
      !labels.every(_label.hasMatch) ||
      !RegExp(r'^[a-z]').hasMatch(labels.last) ||
      labels.last == 'localhost' ||
      port < 1 ||
      port > 65535 ||
      match[3]!.split('/').any((part) => part == '..' || part == '.')) {
    throw invalid;
  }
  return value;
}
