# Lamina Web Beta

The planned pilot URL is `https://lamina-beta.lamina-n.workers.dev`.
The Worker name is `lamina-beta`. The account subdomain is `lamina-n.workers.dev`.
This configuration enables the primary `workers.dev` URL on deployment and
explicitly disables version URLs. No custom domain or extra route is needed.
Anyone with the link can create an account with an email and a password. The
catalog opens after they confirm the email.

Changing this file locally does not create a Worker or a Firebase project.
Keep it local until the hosting, privacy, TLS and deployment decisions are
approved. A deployment makes the hostname reachable immediately.

## Request flow

1. [Worker-first routing](https://developers.cloudflare.com/workers/static-assets/routing/worker-script/)
   sends every request through the Worker, which accepts only its configured
   pilot origin. The Flutter files are public. Only GET and HEAD go to the asset
   binding, without browser headers. Flutter uses fragment navigation. There is
   no SPA fallback.
2. [Firebase Authentication](https://firebase.google.com/docs/auth) holds the
   accounts. The app sends its ID token as `Authorization: Bearer` with each API
   request. The Worker [verifies the token](https://firebase.google.com/docs/auth/admin/verify-id-tokens#verify_id_tokens_using_a_third-party_jwt_library)
   with Google's rotating public keys. It checks RS256, issuer, project, expiry,
   sign-in time, a nonempty user ID and a confirmed email. Anything else gets 401.
   The Worker does not log or forward the token or email.
3. The browser uses `https://lamina-beta.lamina-n.workers.dev/api` as its API base.
   Only GET is accepted under `/api`, except for photo identification below.
   The Worker removes that prefix and
   forwards the five [catalog routes](../backend/README.md#catalog) and
   their supported query keys to one fixed HTTPS Render hostname.
   Use canonical hyphenated UUIDs and the trailing slash on `/api/plants/`.
   Unknown API paths, including `/api/ready` and `/api/health`, return JSON 404.
   There is no cross-origin browser API or OPTIONS requirement.
4. The Worker constructs fresh upstream headers with JSON accept and
   `X-Lamina-Origin-Token`. It never copies browser cookies, bearer credentials,
   the user's identity or the caller's origin header. It declines redirects,
   filters response headers and replaces unexpected upstream pages with
   generic errors. API responses and errors use private, no-store caching.
   Browsers keep photos and fonts for a day. They keep the other app files too, but
   check each one for a new version on every visit. A changed photo or font can
   take a day to appear, so give a changed font a new file name.
5. `POST /api/plants/identify` is the only route that accepts a body. It needs
   the pilot's own `Origin`, an optional `lang`, a JPEG or PNG content type and a
   `Content-Length` of at most 4 MB. The Worker forwards the photo without
   storing it and allows 20 seconds. Each tester can send 5 photos a minute.
   Pl@ntNet's daily quota is shared by all testers.
6. FastAPI verifies the shared origin credential independently. It cannot
   determine tester identity from this credential. Treat disclosure as an
   immediate incident because its holder could bypass sign-in and Worker limits.

## Keeping the server awake

A free Render service [sleeps after 15 minutes without traffic](https://render.com/docs/free#spinning-down-on-idle)
and takes about a minute to wake, longer than the app waits. A
[cron trigger](https://developers.cloudflare.com/workers/configuration/cron-triggers/)
in `wrangler.jsonc` calls `/health` every 10 minutes, without the origin token.
This uses up to 744 of the 750 free hours that Render gives a workspace each
month, so a second free service in the same workspace would stop both. Remove the
trigger when the service moves to a paid plan.

## Local tests

Use Node 24 and pnpm 11 from this directory. The only runtime dependency is
`jose`. The tests sign ephemeral fixtures and mock all network, asset and
rate-limit calls. No credentials or provider login are needed.

```sh
pnpm install --frozen-lockfile --ignore-scripts
node --test worker.test.mjs
```

Run the [backend tests](../backend/README.md#tests) separately. Local Flutter
continues to use FastAPI directly on port 8001. Never add a sign-in bypass
or origin token to a Flutter build for testing.

## Configuration after approval

Use the [backend production settings](../backend/README.md#proposed-production-configuration)
and a clean [Flutter release build](../frontend/README.md#production-web-build).
Only `frontend/build/web/` belongs in the asset binding. Verify the build
contains no development API URL, credentials or unrelated files.

| Setting | Where to configure | Required value |
| --- | --- | --- |
| `LAMINA_WEB_ORIGIN` | Wrangler public variable, already set | `https://lamina-beta.lamina-n.workers.dev` |
| `LAMINA_API_ORIGIN` | Worker binding | Exact approved `https://<service>.onrender.com` origin with no port, path or trailing slash |
| `FIREBASE_PROJECT_ID` | Worker binding and Flutter build | Project ID from Firebase project settings. The Worker and the build must use the same project. |
| `LAMINA_ORIGIN_TOKEN` | Worker secret and Render secret | Same securely generated 32-byte random value encoded as 64 lowercase hex characters |
| `LAMINA_CORS_ORIGINS` | Render only | `https://lamina-beta.lamina-n.workers.dev` |
| `API_BASE_URL` | Flutter build only | `https://lamina-beta.lamina-n.workers.dev/api` |

Supply the two non-secret bindings as reviewed deployment overrides to
the empty Wrangler `vars`. Ensure a subsequent release cannot reset them
to blanks. Use [Worker secrets](https://developers.cloudflare.com/workers/configuration/secrets/)
and Render's encrypted environment settings for the shared credential.
Wrangler's `secrets.required` declares the secret name. Never place its value
in `vars`, shell arguments, a URL, Git, a build log or a browser. Use separate
secrets for separate environments. Missing configuration fails closed.

Keep Worker observability off until redaction has been tested. Disable
request/response captures, ensure provider logs omit query strings, tokens,
cookies and search terms, and retain Uvicorn's `--no-access-log`. Use aggregate
counts, latency and status metrics. Enforce HTTPS on the pilot hostname and the
origin. Disable caching rules that override private responses.

## Firebase project

The free Spark plan is enough for the beta. Do this once in the
[Firebase console](https://console.firebase.google.com/).

1. Create a project without Google Analytics.
2. In Authentication → Sign-in method, enable **Email/Password** and leave email
   link sign-in off. Then enable **Google** with the public-facing name `Lamina`.
   The app has no Google button. Firebase takes the name in its emails from there,
   and shows the project ID without it.
3. In Authentication → Settings, keep email enumeration protection on and set the
   password policy to at least 8 characters with **Require** enforcement.
4. In Authentication → Templates, set the sender name to `Lamina` for the address
   verification and password reset emails.
5. In Project settings, add a web app without Firebase Hosting.
   Its `apiKey`, `appId` and `projectId` are the values
   for the [Flutter build](../frontend/README.md#production-web-build). They
   identify the project and are not secrets.

Firebase sends the confirmation and password reset messages and hosts the pages
they open. The app asks for them in the language it is showing. The Spark plan has
[daily email limits](https://firebase.google.com/docs/auth/limits). Disabling an
account stops new tokens at once, but a token already issued works for up to an hour.

## Cloudflare Access

Access sat in front of the first beta and still covers the other Workers in the
account. `lamina-beta` has its own policy, **Make this Worker public** for all
traffic, so Lamina's sign-in is its only protection. After each deployment, check
that `/api/plants/` returns 401 without a token.

To close the beta quickly, open the Worker's **Security** tab, choose **Manage
Worker policies** and remove that policy. The Access page then returns in front of
the app. Do this before restoring a Worker version older than Firebase sign-in.

## Traffic controls

- Leave alternative URLs disabled. Verify existing aliases, previous versions,
  preview links and any parallel static hosting do not serve an older build. If
  previews are later approved, use a separate Firebase project, secrets and backend.
- Keep all three [rate-limit bindings](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/)
  in distinct account-unique namespaces. Confirm the template IDs are free.
  Each API request uses the Firebase user ID, so testers sharing a mobile
  IP have separate budgets. Limits are 10 per 10 seconds and 60 per minute.
  A denial returns 429 with a conservative `Retry-After`. Binding outages
  fail closed. Counters are approximate and shared per Cloudflare location.
- Consider an additional provider IP rule for abusive traffic before the
  Worker, tuned for shared networks. Confirm plan support, namespace quotas
  and CPU headroom. Worker-first assets consume invocations too. Direct
  Render traffic needs independent provider abuse controls.
- Reject upgrades, and request bodies outside photo identification. The Worker limits application headers
  to 32 KiB, ID tokens to 8 KiB and encoded API queries to 8,192 bytes.
  Keep upstream header, body and connection limits enabled. The origin fetch
  timeout is six seconds. The existing Flutter client times out at eight.

## Release sequence after separate approvals

1. Verify the approved Frankfurt PostgreSQL target, initializer safeguards,
   TLS and read-only role. Confirm the Render service is running with the
   production origin guard and exact CORS origin. Test authenticated readiness.
2. Follow the [production build instructions](../frontend/README.md#production-web-build)
   in a clean release directory. For an offline build with a populated Flutter
   cache, use `flutter pub get --offline --enforce-lockfile`. Verify that
   `frontend/build/web/main.dart.js` contains the exact pilot API base above.
   Rebuild if the hostname changes. Wrangler resolves `../frontend/build/web`
   from this `worker/` directory. Always pair it with the matching release.
3. From `worker/`, install the locked dependencies and run the tests above.
   Use a current Wrangler 4 release supporting rate limits and required
   secrets. Run `wrangler deploy --dry-run` locally and review the entry
   point, asset directory, public origin, required bindings and target name.
4. Stop for explicit approval before uploading, setting a remote secret or
   deploying. For the approved first release, supply the two missing
   public variables with Wrangler `--var` overrides and inject the required
   secret through a protected deployment secret store. Wrangler supports a
   [secrets file](https://developers.cloudflare.com/workers/configuration/secrets/)
   generated outside the repo and asset tree by the secret manager. Keep its
   contents out of command arguments and logs. A standalone `wrangler secret put`
   can deploy a version immediately. Do not use it for local preparation.
5. After approval, deploy the reviewed bundle to the selected account using
   the same variables and verify the primary hostname before distributing it.

## Hosted checks still required

Local tests cannot establish any of the following. Complete these checks
before sharing the pilot link.

- [ ] Check the effective Wrangler configuration, release assets, TLS, DNS,
      Firebase project, aliases and preview settings.
- [ ] Check an anonymous browser gets the sign-in page and 401 from the API.
      Create an account with a new email, confirm it, sign out, reset the
      password and sign in again. Check both messages arrive in Arabic and English.
- [ ] Confirm direct Render `GET /health` returns only generic liveness.
      Check unauthenticated `/ready`, catalog, root and docs return 403.
      Use a trusted server-side probe with the origin credential for readiness.
      Check 200 when available and sanitized 503 on a controlled outage.
- [ ] Verify Arabic and English listing, search, options, filtering, details
      and traits. Check unknown API URLs never return Flutter HTML.
- [ ] Verify actual 429 responses, latency, quota use, error sanitization,
      cookie isolation, log redaction and absence of shared cache hits.
- [ ] Rehearse cancellation and rotation. Disable the `workers.dev`
      URL, rotate both secret stores while closed, restart the backend, verify
      protected readiness and test before reopening. On failure keep
      traffic closed. Roll back only to an origin-protected revision.
