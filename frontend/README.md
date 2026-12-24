# Lamina Web

Arabic-first Flutter Home with English switching. Tested with Flutter 3.44.4 and Dart 3.12.2.

From the repository root in Git Bash, run

```bash
cd frontend
flutter pub get
flutter run -d chrome --web-hostname localhost --web-port 5173 --dart-define=API_BASE_URL=http://127.0.0.1:8001
```

The default API base URL is `http://127.0.0.1:8001`. To use a different server, change the `API_BASE_URL` value and restart Flutter. Home requests `GET /plants/?lang=ar` or `GET /plants/?lang=en` and reads the `language`, `count` and `plants` fields.

Use `http://localhost:5173` for Flutter Web to match the API’s allowed browser origin. If the API is unreachable, Home displays a retry button.

The preview shows up to two catalog entries. The list API supplies no photos, so cards use a leaf symbol. Explore, Traits, Saudi plants and Learn are placeholders. The daily fact awaits verified content.

Run `flutter analyze`, `flutter test` and `flutter build web` from this directory. Flutter generates localizations from the ARB files. Run `flutter gen-l10n` after editing them if necessary.

[IBM Plex Sans Arabic](https://github.com/google/fonts/tree/main/ofl/ibmplexsansarabic) and [Inter](https://github.com/google/fonts/tree/main/ofl/inter) are bundled with their SIL Open Font Licenses in `assets/fonts/`.
