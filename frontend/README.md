# Lamina Web

Arabic-first Flutter catalog with English switching. Tested with Flutter 3.44.4 and Dart 3.12.2.

## Local development

Start the [FastAPI backend](../backend/README.md#local-flutter-web-development)
on port 8001. From the repository root in Git Bash, run

```bash
cd frontend
flutter pub get
flutter run -d chrome --web-hostname localhost --web-port 5173 --dart-define=API_BASE_URL=http://127.0.0.1:8001
```

The development build defaults to `http://127.0.0.1:8001`. To use a different server, change the `--dart-define` value and restart Flutter. Home requests `GET /plants/?lang=ar` or `GET /plants/?lang=en` and reads the `language`, `count` and `plants` fields.

Use `http://localhost:5173` for Flutter Web to match the API’s allowed browser origin. If the API is unreachable, Home displays a retry button.

## Production web build

Run from `frontend/`. The [hosted beta](../worker/README.md)
uses the same `workers.dev` hostname for Flutter and the API. Use the
`/api` prefix. Never use the direct Render URL.
Everything compiled into Flutter is public. Keep all database settings, keys
and private tokens on the backend.

**Git Bash or Linux**

```bash
flutter pub get
export API_BASE_URL='https://lamina-beta.lamina-n.workers.dev/api'
export FIREBASE_API_KEY='<apiKey>' FIREBASE_APP_ID='<appId>' FIREBASE_PROJECT_ID='<projectId>'
dart tool/build_web.dart
```

**PowerShell**

```powershell
flutter pub get
$env:API_BASE_URL = 'https://lamina-beta.lamina-n.workers.dev/api'
$env:FIREBASE_API_KEY = '<apiKey>'
$env:FIREBASE_APP_ID = '<appId>'
$env:FIREBASE_PROJECT_ID = '<projectId>'
dart tool/build_web.dart
```

Take the three Firebase values from the web app in the
[Firebase project settings](../worker/README.md#firebase-project).

Use `tool/build_web.dart` for every release. It checks these values before calling
`flutter build web --release --no-pub --no-web-resources-cdn` with the validated
values as `--dart-define` options. A missing or invalid value exits with code 64.
Only use `build/web/` after a successful command. A failed check can leave a
previous build in place.

- Supply a non-local HTTPS DNS name with an optional port and path prefix.
  The app appends `/plants/`. Omit that suffix from the base.
- Localhost, IP literals, credentials, query strings, fragments and malformed
  URLs are rejected. Validation checks syntax without contacting the server.
- Running Flutter's build command directly bypasses the pre-build check.
  Release startup validates the compiled URL again before making any requests.
  There is no local fallback in release mode. Rebuild to change the URL.
- Set the backend's `LAMINA_CORS_ORIGINS` to
  `https://lamina-beta.lamina-n.workers.dev` without `/api`. Have the operator
  check authenticated readiness separately, then verify a catalog request
  after signing in.

## Accounts

The app opens on the sign-in page until a person signs in to an account with a
confirmed email. `AccountGate` picks the sign-in, create account, reset password or
confirm email page. `FirebaseAccounts` is the only class that talks to Firebase, and
`SignedClient` adds the ID token to HTTPS requests.

A development build without the Firebase values skips sign-in, because the local API
has none. To try the pages locally, add the three values as `--dart-define` options.
Accounts created that way are real accounts in that Firebase project.

## Discovery

- Home previews up to two entries. In Explore, submit a name with Enter or the search icon. Clear the field to reload the catalog.
- Traits loads localized choices from `/plants/traits/options`. Select up to one value per trait. Results use `/plants/search/by-traits` with the selected codes for leaf color, flower color, leaf shape and plant type. Remove a chip to refresh results.
- Tap a card to load `/plants/{id}` and `/plants/{id}/traits`. Switch languages on any screen. Back returns to the previous search.

- On Home, tap "Identify a plant by photo" to take or choose a photo. The browser opens the phone's own camera app, so the page needs no camera permission. The photo is resized to 1280 pixels, which also removes its metadata, and is sent to `POST /plants/identify` only after tapping Identify. Results are ranked suggestions with Pl@ntNet's confidence score, the Arabic and English names, and up to three similar photos with their credits.

Current catalog entries are unverified demo data. Regional records do not establish plant occurrence. The Saudi shortcut links to the full catalog pending verified regional data. Learn and the daily fact remain pending.

Cards and details show the first image recorded for a plant in `plant_images`. Details add its attribution. Without an image, or if it fails to load, both show the sage leaf placeholder.

An `image_url` can be an absolute HTTPS URL or a path such as `/photos/name.webp`. Paths resolve against the web app's own address, so place those files in `web/photos/`.

Run `flutter analyze` and `flutter test` from this directory before the validated build. Flutter generates localizations from the ARB files. Run `flutter gen-l10n` after editing them if necessary.

[IBM Plex Sans Arabic](https://github.com/google/fonts/tree/main/ofl/ibmplexsansarabic) and [Inter](https://github.com/google/fonts/tree/main/ofl/inter) are bundled with their SIL Open Font Licenses in `assets/fonts/`. The Inter file is a subset with Latin letters and the weights 400 to 700, because every font loads before the first screen.
