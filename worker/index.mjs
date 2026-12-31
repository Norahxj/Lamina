import { createRemoteJWKSet, jwtVerify } from "jose";

// Only deployment configuration can choose the two HTTPS destinations.
const renderOrigin = /^https:\/\/[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.onrender\.com$/;
const firebaseProject = /^[a-z][a-z0-9-]{4,28}[a-z0-9]$/;
const firebaseKeys = "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com";
const clockToleranceSeconds = 30;
const hex32 = /^[0-9a-f]{64}$/;
const photoTypes = ["image/jpeg", "image/png"];
const lastingFile = /^\/(?:photos|assets\/assets)\/.+\.(?:webp|ttf)$/;
const maxPhotoBytes = 4 * 1024 * 1024;
const plant = /^\/plants\/[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}(?:\/traits)?$/i;

function configured(env) {
  const token = env.LAMINA_ORIGIN_TOKEN;
  return env.LAMINA_WEB_ORIGIN && renderOrigin.test(env.LAMINA_API_ORIGIN)
    && firebaseProject.test(env.FIREBASE_PROJECT_ID ?? "")
    && typeof token === "string" && hex32.test(token)
    && new Set(token).size > 1 && env.ASSETS?.fetch
    && env.CATALOG_BURST?.limit && env.CATALOG_MINUTE?.limit
    && env.IDENTIFY_MINUTE?.limit;
}

function error(status, detail, headers) {
  return Response.json({ detail }, { status, headers });
}

const publicKeys = createRemoteJWKSet(new URL(firebaseKeys), { timeoutDuration: 2000 });

async function signedInUser(request, env) {
  const [, idToken] = /^Bearer ([\w.-]{1,8192})$/.exec(request.headers.get("Authorization")) ?? [];
  if (!idToken) return null;
  try {
    const { payload } = await jwtVerify(idToken, publicKeys, {
      algorithms: ["RS256"],
      issuer: "https://securetoken.google.com/" + env.FIREBASE_PROJECT_ID,
      audience: env.FIREBASE_PROJECT_ID,
      clockTolerance: clockToleranceSeconds,
      requiredClaims: ["exp", "iat", "sub", "auth_time"],
    });
    const signedIn = payload.auth_time <= Date.now() / 1000 + clockToleranceSeconds;
    return signedIn && payload.email_verified === true && payload.sub ? payload.sub : null;
  } catch {
    return null;
  }
}

function allowedFields(path) {
  if (path === "/plants/") return ["lang", "search"];
  if (path === "/plants/search/by-traits") {
    return ["lang", "leaf_color", "flower_color", "leaf_shape", "plant_type", "habitat"];
  }
  if (path === "/plants/traits/options" || plant.test(path)) return ["lang"];
  return null;
}

async function rateLimited(user, limiters) {
  for (const [limiter, seconds] of limiters) {
    const result = await limiter.limit({ key: user });
    if (result.success !== true) {
      return error(429, "Too many requests", { "Retry-After": String(seconds) });
    }
  }
  return null;
}

function photoError(request, url, env) {
  if (request.method !== "POST") return error(405, "Method not allowed", { Allow: "POST" });
  if (request.headers.get("Origin") !== env.LAMINA_WEB_ORIGIN) return error(403, "Forbidden");
  if (!["", "?lang=ar", "?lang=en"].includes(url.search)) {
    return error(400, "Invalid query parameter");
  }
  if (!photoTypes.includes(request.headers.get("Content-Type"))) {
    return error(415, "Send a JPEG or PNG photo");
  }
  const length = request.headers.get("Content-Length");
  if (!/^[0-9]{1,8}$/.test(length ?? "")) return error(411, "Content-Length required");
  if (Number(length) > maxPhotoBytes) return error(413, "Photo is larger than 4 MB");
  return null;
}

async function identify(request, url, user, env) {
  const limited = await rateLimited(user, [[env.IDENTIFY_MINUTE, 60]]);
  if (limited) return limited;
  const photo = await request.arrayBuffer();
  if (photo.byteLength > maxPhotoBytes) return error(413, "Photo is larger than 4 MB");

  const target = new URL(env.LAMINA_API_ORIGIN);
  target.pathname = "/plants/identify";
  target.search = url.search;
  const response = await fetch(target, {
    method: "POST",
    redirect: "manual",
    cache: "no-store",
    signal: AbortSignal.timeout(20000),
    headers: {
      Accept: "application/json",
      "Content-Type": request.headers.get("Content-Type"),
      "X-Lamina-Origin-Token": env.LAMINA_ORIGIN_TOKEN,
    },
    body: photo,
  });
  if (response.status === 429) return error(429, "Identification limit reached");
  if (response.status === 503) return error(503, "Identification unavailable");
  if (![200, 400, 413, 415, 422].includes(response.status)
      || !/^application\/json(?:;|$)/i.test(response.headers.get("Content-Type"))) {
    return error(502, "Invalid identification response");
  }
  return new Response(response.body, {
    status: response.status,
    headers: { "Content-Type": "application/json" },
  });
}

async function catalog(url, user, env) {
  const path = url.pathname.slice("/api".length);
  const fields = allowedFields(path);
  if (!fields) return error(404, "Not found");
  // URL.search includes the leading '?', unlike the ASGI query string.
  if (url.search.length > 8192 + 1) return error(414, "Query string too long");
  for (const key of url.searchParams.keys()) {
    if (!fields.includes(key)) return error(400, "Invalid query parameter");
  }

  const limited = await rateLimited(user, [[env.CATALOG_BURST, 10], [env.CATALOG_MINUTE, 60]]);
  if (limited) return limited;

  // Assign vetted components individually. Never resolve an incoming URL against
  // the origin or follow a redirect with the server's credential.
  const target = new URL(env.LAMINA_API_ORIGIN);
  target.pathname = path;
  target.search = url.search;
  const response = await fetch(target, {
    method: "GET",
    redirect: "manual",
    cache: "no-store",
    signal: AbortSignal.timeout(6000),
    headers: {
      Accept: "application/json",
      "X-Lamina-Origin-Token": env.LAMINA_ORIGIN_TOKEN,
    },
  });

  // Never propagate origin redirects, cookies, challenges or hosting error pages.
  if (response.status === 503) return error(503, "Catalog unavailable");
  if (response.status === 500) return error(500, "Internal server error");
  if (![200, 400, 404, 414, 422].includes(response.status)
      || !/^application\/json(?:;|$)/i.test(response.headers.get("Content-Type"))) {
    return error(502, "Invalid catalog response");
  }
  return new Response(response.body, {
    status: response.status,
    headers: { "Content-Type": "application/json" },
  });
}

function catalogRequestError(request, api) {
  if (request.method !== "GET" && (api || request.method !== "HEAD")) {
    return error(405, "Method not allowed", { Allow: api ? "GET" : "GET, HEAD" });
  }
  if (request.body || request.headers.has("Transfer-Encoding")
      || ![null, "0"].includes(request.headers.get("Content-Length"))) {
    return error(413, "Request body not allowed");
  }
  return null;
}

async function route(request, env) {
  if (!configured(env)) return error(503, "Service unavailable");
  const url = new URL(request.url);
  if (url.protocol !== "https:") return error(400, "HTTPS required");
  // Refuse alternative hosts even if an alias or a preview is enabled later.
  if (url.origin !== env.LAMINA_WEB_ORIGIN) return error(403, "Forbidden");
  // Avoid treating an ambiguous encoded API prefix as an asset path.
  if (url.pathname.startsWith("//") || url.pathname.split("/", 2)[1].includes("%")) {
    return error(400, "Invalid path");
  }
  const api = /^\/api(?:\/|$)/i.test(url.pathname);
  const identifying = url.pathname === "/api/plants/identify";
  const rejected = identifying
    ? photoError(request, url, env)
    : catalogRequestError(request, api);
  if (rejected) return rejected;
  if (request.headers.has("Upgrade")) return error(400, "Upgrade not allowed");
  let size = 0;
  for (const [key, value] of request.headers) size += key.length + value.length + 4;
  if (size > 32768) return error(431, "Headers too large");

  if (api) {
    const user = await signedInUser(request, env);
    if (!user) return error(401, "Sign in required", { "WWW-Authenticate": "Bearer" });
    return identifying ? identify(request, url, user, env) : catalog(url, user, env);
  }

  // Flutter uses fragment navigation. No SPA fallback or forwarded browser headers.
  url.search = "";
  const cached = request.headers.get("If-None-Match");
  const response = await env.ASSETS.fetch(new Request(url, {
    method: request.method,
    headers: cached ? { "If-None-Match": cached } : {},
  }));
  if (![200, 304].includes(response.status) || !lastingFile.test(url.pathname)) return response;
  const lasting = new Response(response.body, response);
  lasting.headers.set("Cache-Control", "public, max-age=86400");
  return lasting;
}

export default {
  async fetch(request, env) {
    let response;
    try {
      response = await route(request, env);
    } catch {
      // Network, timeout, asset and limiter failures may carry confidential details.
      response = error(503, "Service unavailable");
    }
    const result = new Response(response.body, response);
    if (!result.headers.has("Cache-Control")) {
      result.headers.set("Cache-Control", "private, no-store");
    }
    result.headers.set("X-Content-Type-Options", "nosniff");
    result.headers.set("Referrer-Policy", "no-referrer");
    result.headers.set("X-Frame-Options", "DENY");
    result.headers.set("Content-Security-Policy", "frame-ancestors 'none'; object-src 'none'; base-uri 'self'");
    result.headers.set("Permissions-Policy", "camera=(), microphone=(), geolocation=()");
    return result;
  },
  async scheduled(controller, env) {
    await fetch(new URL("/health", env.LAMINA_API_ORIGIN), { signal: AbortSignal.timeout(90000) });
  },
};
