# Lamina Web

Arabic-first Flutter Home with English switching. Tested with Flutter 3.44.4 and Dart 3.12.2.

From the repository root in PowerShell, run

```powershell
cd frontend
flutter pub get
flutter run -d chrome --web-hostname localhost --web-port 5173
```

Home requests `GET /plants/?lang=ar` or `en` from `http://127.0.0.1:8000`. Override the address by appending `--dart-define=API_BASE_URL=https://your-api.example` to the run command.

For live previews, set `$env:LAMINA_CORS_ORIGINS = "http://localhost:5173"` in the API terminal before starting FastAPI as described in [the backend guide](../backend/README.md). Restart that process if already running. Without browser access, Home displays a retry button.

The preview shows up to two catalog entries. The list API supplies no photos, so cards use a leaf symbol. Explore, Traits, Saudi plants and Learn are placeholders. The daily fact awaits verified content.

Run `flutter analyze`, `flutter test` and `flutter build web` from this directory. Flutter generates localizations from the ARB files. Run `flutter gen-l10n` after editing them if necessary.

[IBM Plex Sans Arabic](https://github.com/google/fonts/tree/main/ofl/ibmplexsansarabic) and [Inter](https://github.com/google/fonts/tree/main/ofl/inter) are bundled with their SIL Open Font Licenses in `assets/fonts/`.
