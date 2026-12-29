typedef FirebaseSettings = ({String apiKey, String appId, String projectId});

const firebaseSettings = (
  apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
  appId: String.fromEnvironment('FIREBASE_APP_ID'),
  projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
);

final _apiKey = RegExp(r'^AIza[A-Za-z0-9_-]{35}$');
final _webAppId = RegExp(r'^1:([0-9]+):web:[0-9a-f]+$');
final _projectId = RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$');

FirebaseSettings requireFirebaseSettings(FirebaseSettings settings) {
  void check(String name, String value, RegExp format) {
    if (!format.hasMatch(value)) {
      throw FormatException('$name is missing or malformed.');
    }
  }

  check('FIREBASE_API_KEY', settings.apiKey, _apiKey);
  check('FIREBASE_APP_ID', settings.appId, _webAppId);
  check('FIREBASE_PROJECT_ID', settings.projectId, _projectId);
  return settings;
}

String senderId(String webAppId) => _webAppId.firstMatch(webAppId)![1]!;
