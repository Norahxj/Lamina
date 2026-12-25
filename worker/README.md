# Lamina invite-only Web Beta

This is an unconnected Worker configuration. There is no domain route, account
ID or production value in the template. Both `workers.dev` and version preview
URLs are disabled. Keep the service unexposed until hosting, spending, data
location, TLS, deployment and invitations have each been approved.

## Request flow

1. [Cloudflare Access](https://developers.cloudflare.com/workers/configuration/cloudflare-access/)
   enforces the tester allowlist before the Worker runs. The Worker also
   [verifies the Access application token](https://developers.cloudflare.com/cloudflare-one/access-controls/applications/http-apps/authorization-cookie/validating-json/)
   on every request. Static Assets uses an internal router that does not
   propagate `ctx.access`. The signed `Cf-Access-Jwt-Assertion` must reach the
   Worker. It checks RS256, the team's rotating public keys, issuer, audience,
   expiry, any not-before time, application token type and a nonempty subject.
   Missing assertions and failed verification deny access.
2. [Worker-first routing](https://developers.cloudflare.com/workers/static-assets/routing/worker-script/)
   protects assets too. Only GET and HEAD go to the asset binding, without
   browser headers. Flutter uses fragment navigation. There is no SPA fallback.
3. The browser uses `https://beta.example.org/api` as its example API base.
   Only GET is accepted under `/api`. The Worker removes that prefix and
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
5. FastAPI verifies the shared origin credential independently. It cannot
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
| `LAMINA_API_ORIGIN` | Worker binding | Exact approved `https://<service>.onrender.com` origin with no port, path or trailing slash |
| `ACCESS_ISSUER` | Worker binding | Exact team issuer `https://<team>.cloudflareaccess.com` without a trailing slash |
| `ACCESS_AUD` | Worker binding | The dedicated Access application's 64-character lowercase hex audience tag |
| `LAMINA_ORIGIN_TOKEN` | Worker secret and Render secret | Same securely generated 32-byte random value encoded as 64 lowercase hex characters |
| `LAMINA_CORS_ORIGINS` | Render only | Exact HTTPS frontend origin without `/api` or trailing slash |
| `API_BASE_URL` | Flutter build only | Same frontend origin with `/api` appended |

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
counts, latency and status metrics. Enforce HTTPS on the custom domain and the
origin. Disable caching rules that override private responses.

## Invite policy and controls

- Configure a dedicated Access application for this Worker with **All traffic**
  covering production and previews. Before making a route reachable, replace
  broad default policies with a single Allow policy for the exact invited
  addresses. Enable [email one-time PIN](https://developers.cloudflare.com/cloudflare-one/integrations/identity-providers/one-time-pin/)
  or an approved identity provider. Set a short session lifetime. Avoid
  Everyone, whole-domain rules, Bypass and service-token policies.
- Leave alternative URLs disabled. Verify existing aliases, previous versions,
  preview links and any parallel static hosting cannot serve the build outside
  Access. If previews are later approved, isolate their audience, secrets and
  backend from production and verify Access independently.
- Keep both [rate-limit bindings](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/)
  in distinct account-unique namespaces. Confirm the template IDs are free.
  Each catalog request uses the verified subject, so testers sharing a mobile
  IP have separate budgets. Limits are 10 per 10 seconds and 60 per minute.
  A denial returns 429 with a conservative `Retry-After`. Binding outages
  fail closed. Counters are approximate and shared per Cloudflare location.
- Consider an additional provider IP rule for abusive traffic before the
  Worker, tuned for shared networks. Confirm plan support, namespace quotas
  and CPU headroom. Worker-first assets consume invocations too. Direct
  Render traffic needs independent provider abuse controls.
- Reject request bodies and upgrades. The Worker limits application headers
  to 32 KiB, assertions to 16 KiB and encoded API queries to 8,192 bytes.
  Keep upstream header, body and connection limits enabled. The origin fetch
  timeout is six seconds. The existing Flutter client times out at eight.

## Hosted checks still required

Local tests cannot establish any of the following. Complete these checks
before sending invitations.

- [ ] Check the effective Wrangler configuration, release assets, TLS, DNS,
      Access policy order, audience, aliases and preview settings.
- [ ] Verify anonymous, uninvited, expired and revoked users cannot retrieve
      HTML, JS, individual assets or API results. Revoke active sessions when
      removing a tester. Verify an invited browser can load Flutter and the
      Worker receives a valid assertion on both navigation and asset requests.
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
