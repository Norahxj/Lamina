# Lamina Web

Arabic-first Flutter catalog with English switching. Tested with Flutter 3.44.4 and Dart 3.12.2.

From the repository root in Git Bash, run

```bash
cd frontend
flutter pub get
flutter run -d chrome --web-hostname localhost --web-port 5173 --dart-define=API_BASE_URL=http://127.0.0.1:8001
```

The default API base URL is `http://127.0.0.1:8001`. To use a different server, change the `API_BASE_URL` value and restart Flutter. Home requests `GET /plants/?lang=ar` or `GET /plants/?lang=en` and reads the `language`, `count` and `plants` fields.

Use `http://localhost:5173` for Flutter Web to match the API’s allowed browser origin. If the API is unreachable, Home displays a retry button.

## Discovery

- Home previews up to two entries. In Explore, submit a name with Enter or the search icon. Clear the field to reload the catalog.
- Traits loads localized choices from `/plants/traits/options`. Select up to one value per trait. Results use `/plants/search/by-traits` with the selected codes for leaf color, flower color, leaf shape and plant type. Remove a chip to refresh results.
- Tap a card to load `/plants/{id}` and `/plants/{id}/traits`. Switch languages on any screen. Back returns to the previous search.

Current catalog entries are unverified demo data. Regional records do not establish plant occurrence. The Saudi shortcut links to the full catalog pending verified regional data. Learn and the daily fact remain pending.

List responses contain no photos. Cards use a sage leaf placeholder. Details use the first API image when available and fall back to the leaf if it fails to load.

Run `flutter analyze`, `flutter test` and `flutter build web` from this directory. Flutter generates localizations from the ARB files. Run `flutter gen-l10n` after editing them if necessary.

[IBM Plex Sans Arabic](https://github.com/google/fonts/tree/main/ofl/ibmplexsansarabic) and [Inter](https://github.com/google/fonts/tree/main/ofl/inter) are bundled with their SIL Open Font Licenses in `assets/fonts/`.
