import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { readFileSync } from "node:fs";
import { after, beforeEach, test } from "node:test";
import { exportJWK, generateKeyPair, SignJWT } from "jose";
import worker from "./index.mjs";

// Ephemeral test credentials. No account, local dotenv files or network needed.
const config = JSON.parse(readFileSync(new URL("./wrangler.jsonc", import.meta.url)));
const web = config.vars.LAMINA_WEB_ORIGIN;
const origin = "https://beta-test.onrender.com";
const project = "lamina-test";
const issuer = "https://securetoken.google.com/" + project;
const keysUrl = "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com";
const token = randomBytes(32).toString("hex");
const { publicKey, privateKey } = await generateKeyPair("RS256");
const jwk = { ...(await exportJWK(publicKey)), kid: "test", alg: "RS256" };
const now = Math.floor(Date.now() / 1000);
function sign(changes = {}, key = privateKey) {
  return new SignJWT({
    iss: issuer, aud: project, sub: "tester", email: "tester@example.org",
    email_verified: true, auth_time: now - 60, iat: now - 60, exp: now + 300, ...changes,
  }).setProtectedHeader({ alg: "RS256", kid: jwk.kid }).sign(key);
}
const valid = await sign();
const originalFetch = globalThis.fetch;
const revalidate = "public, max-age=0, must-revalidate";
let env, upstream, assets, calls, limits, keyRequests;

beforeEach(() => {
  calls = [];
  assets = [];
  limits = [];
  keyRequests = [];
  upstream = () => Response.json({ language: "ar", count: 0, plants: [] });
  // Replace every outbound fetch, including the public key lookup.
  globalThis.fetch = async (url, options) => {
    if (String(url) === keysUrl) {
      keyRequests.push(options);
      return Response.json({ keys: [jwk] });
    }
    calls.push({ url: String(url), ...options });
    return upstream();
  };
  const limiter = { limit: async ({ key }) => {
    limits.push(key);
    return { success: true };
  } };
  env = {
    LAMINA_WEB_ORIGIN: web,
    FIREBASE_PROJECT_ID: project,
    LAMINA_API_ORIGIN: origin, LAMINA_ORIGIN_TOKEN: token,
    CATALOG_BURST: limiter, CATALOG_MINUTE: limiter, IDENTIFY_MINUTE: limiter,
    ASSETS: { fetch: async request => {
      assets.push(request);
      const headers = { ETag: '"release"', "Cache-Control": revalidate };
      if (request.headers.get("If-None-Match") === '"release"') {
        return new Response(null, { status: 304, headers });
      }
      return new Response("asset", { headers: { ...headers, "Content-Type": "text/html" } });
    } },
  };
});
after(() => { globalThis.fetch = originalFetch; });

function visit(path, { method = "GET", jwt = path.startsWith("/api") ? valid : null, headers = {}, host = web } = {}) {
  const request = new Request(host + path, {
    method, headers: { ...headers, ...(jwt ? { Authorization: "Bearer " + jwt } : {}) },
  });
  return worker.fetch(request, env);
}

test("the pilot uses only the intended workers.dev URL and runs before every asset", () => {
  assert.equal(config.name, "lamina-beta");
  assert.equal(config.workers_dev, true);
  assert.equal(config.preview_urls, false);
  assert.equal(config.route, undefined);
  assert.equal(config.routes, undefined);
  assert.equal(web, "https://" + config.name + ".lamina-n.workers.dev");
  assert.equal(config.observability.enabled, false);
  assert.deepEqual(config.assets, {
    directory: "../frontend/build/web", binding: "ASSETS",
    run_worker_first: true, not_found_handling: "none",
  });
  assert.deepEqual(config.secrets.required, ["LAMINA_ORIGIN_TOKEN"]);
  assert.deepEqual(config.vars, {
    LAMINA_WEB_ORIGIN: web, LAMINA_API_ORIGIN: "", FIREBASE_PROJECT_ID: "",
  });
  assert.deepEqual(config.ratelimits.map(r => [r.name, r.simple.limit, r.simple.period]),
    [["CATALOG_BURST", 10, 10], ["CATALOG_MINUTE", 60, 60], ["IDENTIFY_MINUTE", 5, 60]]);
  assert.equal(new Set(config.ratelimits.map(r => r.namespace_id)).size, 3);
});

test("anyone can load the app files, which receive no visitor headers", async () => {
  const result = await visit("/?discard=1", { headers: { Cookie: "private", Authorization: "private" } });
  assert.equal(result.status, 200);
  assert.equal(await result.text(), "asset");
  assert.equal(assets[0].url, web + "/");
  assert.deepEqual([...assets[0].headers.keys()], []);
  assert.equal((await visit("/main.dart.js", { method: "HEAD" })).status, 200);
  assert.equal(keyRequests.length + calls.length + limits.length, 0);
  assert.equal(result.headers.get("X-Frame-Options"), "DENY");
  assert.equal(result.headers.get("Referrer-Policy"), "no-referrer");
  assert.equal(result.headers.get("Cache-Control"), revalidate);
});

test("a browser downloads an app file again only after it changes", async () => {
  const same = await visit("/main.dart.js", { headers: { "If-None-Match": '"release"' } });
  assert.equal(same.status, 304);
  assert.equal(same.headers.get("ETag"), '"release"');
  const changed = await visit("/main.dart.js", { headers: { "If-None-Match": '"older"' } });
  assert.equal(changed.status, 200);
  assert.equal(await changed.text(), "asset");
});

test("a browser keeps photos and fonts for a day, and other files are checked", async () => {
  for (const path of ["/photos/a.webp", "/photos/small/a.webp", "/assets/assets/lands/sands.webp", "/assets/assets/fonts/a.ttf"]) {
    assert.equal((await visit(path)).headers.get("Cache-Control"), "public, max-age=86400");
    const same = await visit(path, { headers: { "If-None-Match": '"release"' } });
    assert.equal(same.status, 304);
    assert.equal(same.headers.get("Cache-Control"), "public, max-age=86400");
  }
  for (const path of ["/", "/main.dart.js", "/assets/AssetManifest.bin.json", "/icons/Icon-192.png"]) {
    assert.equal((await visit(path)).headers.get("Cache-Control"), revalidate);
  }
});

test("a missing photo is not kept", async () => {
  env.ASSETS.fetch = async () => new Response(null, { status: 404, headers: { "Cache-Control": revalidate } });
  assert.equal((await visit("/photos/none.webp")).headers.get("Cache-Control"), revalidate);
});

test("every ten minutes the server gets one health request without the origin token", async () => {
  assert.deepEqual(config.triggers.crons, ["*/10 * * * *"]);
  await worker.scheduled({}, env);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, origin + "/health");
  assert.equal(new Headers(calls[0].headers).has("X-Lamina-Origin-Token"), false);
});

test("each account has its own limits and public key requests contain no secrets", async () => {
  const jwt = await sign({ email: "new.user@example.net", sub: "second" });
  assert.equal((await visit("/api/plants/?lang=en", { jwt })).status, 200);
  assert.equal((await visit("/api/plants/?lang=en")).status, 200);
  assert.deepEqual(limits, ["second", "second", "tester", "tester"]);
  const justSignedIn = await sign({ auth_time: now + 5, iat: now + 5 });
  assert.equal((await visit("/api/plants/", { jwt: justSignedIn })).status, 200);
  assert.equal(keyRequests.length, 1);
  assert.equal(new Headers(keyRequests[0].headers).has("X-Lamina-Origin-Token"), false);
});

test("a catalog answer is never stored, even when Render allows it", async () => {
  upstream = () => Response.json({ plants: [] }, { headers: { "Cache-Control": "public, max-age=60" } });
  const response = await visit("/api/plants/");
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("Cache-Control"), "private, no-store");
});

test("a valid account token cannot serve aliases, previews or other hosts", async () => {
  for (const host of [
    "https://abc12345-lamina-beta.lamina-n.workers.dev",
    "https://other.lamina-n.workers.dev", web + ".example.org", web + ":8443",
  ]) {
    for (const path of ["/", "/main.dart.js", "/api/plants/"]) {
      assert.equal((await visit(path, { host })).status, 403);
    }
  }
  assert.equal(keyRequests.length + assets.length + calls.length + limits.length, 0);
});

test("anonymous requests cannot reach any catalog operation", async () => {
  const id = "12345678-1234-4321-89ab-1234567890ab";
  for (const path of [
    "/api", "/api/plants/", "/api/plants/search/by-traits", "/api/plants/traits/options",
    "/api/plants/" + id, "/api/plants/" + id + "/traits", "/api/unknown",
  ]) {
    const response = await visit(path, { jwt: null });
    assert.equal(response.status, 401);
    assert.equal(response.headers.get("WWW-Authenticate"), "Bearer");
    assert.equal(response.headers.get("Cache-Control"), "private, no-store");
  }
  assert.equal(keyRequests.length + assets.length + calls.length + limits.length, 0);
});

test("only a current token of a confirmed account in this project is accepted", async () => {
  const other = await generateKeyPair("RS256");
  const unsigned = Buffer.from('{"alg":"none"}').toString("base64url") + "." + valid.split(".")[1] + ".";
  for (const jwt of [
    "not-a-token", valid + "," + valid, unsigned, "a".repeat(8193), await sign({}, other.privateKey),
    await sign({ iss: "https://securetoken.google.com/other-project" }), await sign({ aud: "other-project" }),
    await sign({ exp: now - 60 }), await sign({ exp: undefined }),
    await sign({ auth_time: now + 300 }), await sign({ auth_time: undefined }),
    await sign({ sub: "" }), await sign({ sub: undefined }),
    await sign({ email_verified: false }), await sign({ email_verified: undefined }),
    await sign({ email_verified: "true" }),
  ]) {
    const result = await visit("/api/plants/", { jwt, headers: {
      "Cf-Access-Authenticated-User-Email": "test@example.org",
      "X-Lamina-Origin-Token": token, Cookie: "session=" + valid,
    } });
    assert.equal(result.status, 401);
    assert.deepEqual(await result.json(), { detail: "Sign in required" });
  }
  assert.equal(calls.length + assets.length + limits.length, 0);
});

test("unavailable public keys deny access without exposing error details", async () => {
  const isolated = await import("./index.mjs?unavailable-keys");
  globalThis.fetch = async () => { throw new Error("private key service diagnostics"); };
  const request = new Request(web + "/api/plants/", { headers: { Authorization: "Bearer " + valid } });
  const response = await isolated.default.fetch(request, env);
  assert.equal(response.status, 401);
  assert.deepEqual(await response.json(), { detail: "Sign in required" });
  assert.equal(limits.length, 0);
});

test("missing bindings and invalid destinations fail closed before any fetch", async () => {
  const base = env;
  for (const name of Object.keys(base)) {
    env = { ...base, [name]: undefined };
    assert.equal((await visit("/api/plants/")).status, 503);
    assert.equal((await visit("/")).status, 503);
  }
  for (const value of [
    "http://api.onrender.com", "https://localhost", "https://127.0.0.1",
    origin + "/", origin + ":443", origin + ".example.org", origin + "?next=1",
    origin + "#x", origin + "/plants", "https://user@api.onrender.com", "https://example.org",
  ]) {
    env = { ...base, LAMINA_API_ORIGIN: value };
    assert.equal((await visit("/api/plants/")).status, 503);
  }
  for (const changes of [
    { LAMINA_ORIGIN_TOKEN: "" }, { LAMINA_ORIGIN_TOKEN: "a".repeat(64) },
    { LAMINA_ORIGIN_TOKEN: token + "\n" }, { FIREBASE_PROJECT_ID: " " },
    { FIREBASE_PROJECT_ID: "Lamina/other" },
  ]) {
    env = { ...base, ...changes };
    assert.equal((await visit("/api/plants/")).status, 503);
  }
  assert.equal(keyRequests.length + calls.length + assets.length, 0);
});

test("all five routes keep their query and send only JSON accept and the origin token", async () => {
  const id = "12345678-1234-4321-89ab-1234567890ab";
  const paths = [
    "/plants/?lang=ar&search=%D8%B3%D8%AF%D8%B1",
    "/plants/traits/options?lang=en",
    "/plants/search/by-traits?leaf_shape=x&plant_type=tree&leaf_color=a&flower_color=b&habitat=sands",
    "/plants/" + id, "/plants/" + id + "/traits?lang=ar",
  ];
  for (const path of paths) {
    const response = await visit("/api" + path, { headers: {
      Cookie: "private", "X-Forwarded-Host": "other.example.org",
      "X-Lamina-Origin-Token": "client-supplied", "Cf-Access-Client-Secret": "private",
    } });
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { language: "ar", count: 0, plants: [] });
    const call = calls.at(-1);
    assert.equal(call.url, origin + path);
    assert.equal(call.method, "GET");
    assert.equal(call.cache, "no-store");
    assert.equal(call.redirect, "manual");
    assert.ok(call.signal instanceof AbortSignal);
    assert.deepEqual(Object.keys(call.headers).sort(), ["Accept", "X-Lamina-Origin-Token"]);
    assert.ok(call.headers["X-Lamina-Origin-Token"] === token);
  }
  assert.equal(calls.length, paths.length);
  assert.deepEqual(limits, Array(paths.length * 2).fill("tester"));
  assert.equal(assets.length, 0);
});

test("no generic proxy, health, readiness, docs or Flutter fallback under /api", async () => {
  for (const suffix of [
    "", "/", "/health", "/ready", "/docs", "/openapi.json", "//other.example.org/plants/",
    "/https://other.example.org", "/plants/%2f%2fother.example.org", "/plants/unknown",
    "/plants/traits/options/extra", "/index.html",
  ]) {
    const response = await visit("/api" + suffix, { headers: { "Sec-Fetch-Mode": "navigate" } });
    assert.equal(response.status, 404);
    assert.deepEqual(await response.json(), { detail: "Not found" });
  }
  assert.equal((await visit("/api/plants/?url=https://other.example.org")).status, 400);
  for (const path of ["//other.example.org/", "/%61pi/plants/", "/api%2fplants/"]) {
    assert.equal((await visit(path)).status, 400);
  }
  assert.equal(calls.length + assets.length, 0);
});

test("unsafe methods, bodies, oversized input and upgrades never reach the origin", async () => {
  const plain = new Request(web.replace("https:", "http:") + "/api/plants/");
  assert.equal((await worker.fetch(plain, env)).status, 400);
  for (const method of ["POST", "PUT", "PATCH", "DELETE", "OPTIONS", "HEAD"]) {
    const response = await visit("/api/plants/", { method });
    assert.equal(response.status, 405);
    assert.equal(response.headers.get("Allow"), "GET");
  }
  assert.equal((await visit("/", { method: "POST" })).status, 405);
  for (const [headers, status] of [
    [{ "Content-Length": "1" }, 413], [{ "Transfer-Encoding": "chunked" }, 413],
    [{ Upgrade: "websocket" }, 400], [{ "X-Large": "a".repeat(32768) }, 431],
  ]) {
    assert.equal((await visit("/api/plants/", { headers })).status, status);
  }
  assert.equal((await visit("/api/plants/?search=" + "a".repeat(8192))).status, 414);
  assert.equal(calls.length + assets.length, 0);
});

test("both rate limits return 429 with a retry interval and fail closed on outage", async () => {
  for (const [name, seconds] of [["CATALOG_BURST", "10"], ["CATALOG_MINUTE", "60"]]) {
    const original = env[name];
    env[name] = { limit: async () => ({ success: false }) };
    const response = await visit("/api/plants/");
    assert.equal(response.status, 429);
    assert.equal(response.headers.get("Retry-After"), seconds);
    env[name] = { limit: async () => { throw new Error("private"); } };
    assert.equal((await visit("/api/plants/")).status, 503);
    env[name] = original;
  }
  assert.equal(calls.length, 0);
});

test("preserve safe catalog errors without origin headers, redirects or diagnostics", async () => {
  for (const status of [400, 404, 414, 422]) {
    upstream = () => Response.json({ detail: "validation" }, { status, headers: {
      "Set-Cookie": "private", "X-Lamina-Origin-Token": token, "Access-Control-Allow-Origin": "*",
    } });
    const response = await visit("/api/plants/?lang=ar&lang=en");
    assert.equal(response.status, status);
    assert.deepEqual(await response.json(), { detail: "validation" });
    for (const name of ["Set-Cookie", "X-Lamina-Origin-Token", "Access-Control-Allow-Origin"]) {
      assert.equal(response.headers.has(name), false);
    }
  }
  for (const [status, expected] of [[200, 502], [307, 502], [403, 502], [500, 500], [503, 503]]) {
    upstream = () => new Response("private", { status, headers: { Location: "https://other.example.org" } });
    const response = await visit("/api/plants/");
    assert.equal(response.status, expected);
    assert.equal(response.headers.has("Location"), false);
    assert.equal((await response.text()).includes("private"), false);
  }
  upstream = () => { throw new Error(token); };
  const result = await visit("/api/plants/");
  assert.equal(result.status, 503);
  assert.deepEqual(await result.json(), { detail: "Service unavailable" });
});

function sendPhoto({ body = "photo", method = "POST", query = "?lang=ar", headers = {}, jwt = valid } = {}) {
  const request = new Request(web + "/api/plants/identify" + query, {
    method,
    body: method === "POST" ? body : undefined,
    headers: {
      Origin: web, "Content-Type": "image/jpeg", "Content-Length": String(body.length),
      ...headers, ...(jwt ? { Authorization: "Bearer " + jwt } : {}),
    },
  });
  return worker.fetch(request, env);
}

test("a signed-in photo reaches only the identify route with fresh headers", async () => {
  upstream = () => Response.json({ language: "ar", count: 0, candidates: [] });
  const response = await sendPhoto({ headers: { Cookie: "private" } });
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("Cache-Control"), "private, no-store");
  assert.equal(calls.length, 1);
  const [call] = calls;
  assert.equal(call.url, origin + "/plants/identify?lang=ar");
  assert.equal(call.method, "POST");
  assert.equal(call.redirect, "manual");
  assert.equal(Buffer.from(call.body).toString(), "photo");
  assert.deepEqual(Object.keys(call.headers).sort(), ["Accept", "Content-Type", "X-Lamina-Origin-Token"]);
  assert.deepEqual(limits, ["tester"]);
});

test("invalid photo requests never reach the origin", async () => {
  for (const [options, status] of [
    [{ jwt: null }, 401], [{ method: "GET" }, 405],
    [{ headers: { Origin: "https://other.example.org" } }, 403],
    [{ headers: { "Content-Type": "image/gif" } }, 415],
    [{ headers: { "Content-Length": "" } }, 411],
    [{ headers: { "Content-Length": String(4 * 1024 * 1024 + 1) } }, 413],
    [{ body: "x".repeat(4 * 1024 * 1024 + 1), headers: { "Content-Length": "5" } }, 413],
    [{ query: "?lang=ar&url=x" }, 400],
  ]) {
    assert.equal((await sendPhoto(options)).status, status);
  }
  env.IDENTIFY_MINUTE = { limit: async () => ({ success: false }) };
  assert.equal((await sendPhoto()).status, 429);
  assert.equal(calls.length, 0);
});

test("identification failures stay generic", async () => {
  for (const [status, expected] of [[429, 429], [503, 503], [500, 502], [403, 502], [307, 502]]) {
    upstream = () => new Response("private", { status, headers: { Location: "https://other.example.org" } });
    const response = await sendPhoto();
    assert.equal(response.status, expected);
    assert.equal((await response.text()).includes("private"), false);
  }
});
