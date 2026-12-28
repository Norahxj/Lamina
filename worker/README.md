# Lamina email-verified Web Beta

The planned pilot URL is `https://lamina-beta.lamina-n.workers.dev`.
The Worker name is `lamina-beta`. The account subdomain is `lamina-n.workers.dev`.
This configuration enables the primary `workers.dev` URL on deployment and
explicitly disables version URLs. No custom domain or extra route is needed.
Anyone who obtains the link and completes email verification can sign in.
The link can be forwarded. Access requires no predefined email list.

Changing this file locally does not create a Worker or set up Access.
Keep it local until the hosting, privacy, TLS and deployment decisions are
approved. A deployment makes the hostname reachable immediately.

## Request flow

1. [Cloudflare Access](https://developers.cloudflare.com/workers/configuration/cloudflare-access/)
   enforces the account-wide One-time PIN policy before the Worker runs.
   The Worker accepts only its configured pilot origin and also
   [verifies the Access application token](https://developers.cloudflare.com/cloudflare-one/access-controls/applications/http-apps/authorization-cookie/validating-json/)
   on every request. Static Assets uses an internal router that does not
   propagate `ctx.access`. The signed `Cf-Access-Jwt-Assertion` must reach the
   Worker. It checks RS256, the team's rotating public keys, issuer, audience,
   expiry, any not-before time, application token type, a nonempty user subject
   and a signed email claim. The login method is enforced by Access. No email
   is logged, forwarded to Render or used as the rate-limit key by the Worker.
   Missing assertions and failed verification deny access.
2. [Worker-first routing](https://developers.cloudflare.com/workers/static-assets/routing/worker-script/)
   protects assets too. Only GET and HEAD go to the asset binding, without
   browser headers. Flutter uses fragment navigation. There is no SPA fallback.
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
   Access identity or the caller's origin header. It declines redirects,
   filters response headers and replaces unexpected upstream pages with
   generic errors. Responses use private, no-store caching.
5. `POST /api/plants/identify` is the only route that accepts a body. It needs
   the pilot's own `Origin`, an optional `lang`, a JPEG or PNG content type and a
   `Content-Length` of at most 4 MB. The Worker forwards the photo without
   storing it and allows 20 seconds. Each tester can send 5 photos a minute.
   Pl@ntNet's daily quota is shared by all testers.
6. FastAPI verifies the shared origin credential independently. It cannot
   determine tester identity from this credential. Treat disclosure as an
   immediate incident because its holder could bypass Access and Worker limits.

## Local tests

Use Node 24 and pnpm 11 from this directory. The only runtime dependency is
`jose`. The tests sign ephemeral fixtures and mock all network, asset and
rate-limit calls. No credentials or provider login are needed.

```sh
pnpm install --frozen-lockfile --ignore-scripts
node --test worker.test.mjs
```

Run the [backend tests](../backend/README.md#tests) separately. Local Flutter
continues to use FastAPI directly on port 8001. Never add an Access bypass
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
| `ACCESS_ISSUER` | Worker binding | Exact Zero Trust team issuer `https://<team>.cloudflareaccess.com` without a trailing slash. Read the team domain independently of the Workers subdomain. |
| `ACCESS_AUD` | Worker binding | The 64-character lowercase hex Application Audience tag of the effective account-wide Access application. Never substitute a policy ID, account ID or Worker name. |
| `LAMINA_ORIGIN_TOKEN` | Worker secret and Render secret | Same securely generated 32-byte random value encoded as 64 lowercase hex characters |
| `LAMINA_CORS_ORIGINS` | Render only | `https://lamina-beta.lamina-n.workers.dev` |
| `API_BASE_URL` | Flutter build only | `https://lamina-beta.lamina-n.workers.dev/api` |

Supply the three non-secret bindings as reviewed deployment overrides to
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

## Account-wide Access and controls

- Confirm **Protect all Workers → All traffic** uses the Allow policy
  `Lamina Beta - Email Verified Access` with **Include → Login methods →
  One-time PIN**. This [matches any successful OTP login](https://developers.cloudflare.com/cloudflare-one/access-controls/policies/common-policies/).
  Check for additional Allow, Bypass, Everyone or service-token policies.
  Hostname/path rules and Worker-specific rules take precedence over the
  account default. Verify none overrides protection for this hostname or
  its API. Review other Workers that inherit the same broad login policy.
- In Zero Trust → Access controls → Applications, identify the matching
  account-wide Workers application and copy its Application Audience tag
  from Additional settings. Keep the expected issuer and audience pinned.
  Verify the team domain in Zero Trust settings. An account-wide audience
  may be shared by multiple Workers. Avoid other Workers that expose tokens.
  Monitor Free-plan seats and request volume as the link circulates.
- Leave alternative URLs disabled. Verify existing aliases, previous versions,
  preview links and any parallel static hosting cannot serve the build outside
  Access. If previews are later approved, isolate their audience, secrets and
  backend from production and verify Access independently.
- Keep all three [rate-limit bindings](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/)
  in distinct account-unique namespaces. Confirm the template IDs are free.
  Each catalog request uses the verified subject, so testers sharing a mobile
  IP have separate budgets. Limits are 10 per 10 seconds and 60 per minute.
  A denial returns 429 with a conservative `Retry-After`. Binding outages
  fail closed. Counters are approximate and shared per Cloudflare location.
- Consider an additional provider IP rule for abusive traffic before the
  Worker, tuned for shared networks. Confirm plan support, namespace quotas
  and CPU headroom. Worker-first assets consume invocations too. Direct
  Render traffic needs independent provider abuse controls.
- Reject upgrades, and request bodies outside photo identification. The Worker limits application headers
  to 32 KiB, assertions to 16 KiB and encoded API queries to 8,192 bytes.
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
   deploying. For the approved first release, supply the three missing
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
      Access policy order, audience, aliases and preview settings.
- [ ] Check an anonymous browser and expired or revoked sessions cannot
      retrieve HTML, JS, fonts, WASM or API results without signing in again.
      Verify a previously unlisted email can sign in by PIN, load Flutter
      and call the API. Confirm valid assertions reach both assets and API.
      Revocation alone does not prevent a user from verifying again.
- [ ] Confirm direct Render `GET /health` returns only generic liveness.
      Check unauthenticated `/ready`, catalog, root and docs return 403.
      Use a trusted server-side probe with the origin credential for readiness.
      Check 200 when available and sanitized 503 on a controlled outage.
- [ ] Verify Arabic and English listing, search, options, filtering, details
      and traits. Check unknown API URLs never return Flutter HTML.
- [ ] Verify actual 429 responses, latency, quota use, error sanitization,
      cookie isolation, log redaction and absence of shared cache hits.
- [ ] Rehearse cancellation and rotation. Close traffic at Access, rotate
      both secret stores while closed, restart the backend, verify protected
      readiness and test through Access before reopening. On failure keep
      traffic closed. Roll back only to an origin-protected revision.
