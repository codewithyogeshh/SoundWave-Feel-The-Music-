// Same-origin proxy for the JioSaavn catalog API.
//
// The Flutter web build runs inside the browser, and www.jiosaavn.com/api.php
// sends no CORS headers, so direct calls from the page are blocked. This
// endpoint forwards the query to the upstream API server-side and returns the
// JSON, which makes the catalog work on the deployed site while the mobile
// builds keep calling the API directly.
//
// Only the four calls the app actually makes are forwarded, and each caller is
// rate limited, so this function cannot be used as a free scraping proxy
// against the upstream API or the project's hosting quota.

const UPSTREAM = 'https://www.jiosaavn.com/api.php';
const UPSTREAM_TIMEOUT_MS = 8000;

const UPSTREAM_HEADERS = {
  'User-Agent':
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
  Accept: 'application/json, text/plain, */*',
  Referer: 'https://www.jiosaavn.com/',
};

/** Every upstream call the Flutter client uses, and nothing else. */
const ALLOWED_CALLS = new Set([
  'search.getResults',
  'song.getDetails',
  'playlist.getDetails',
  'autocomplete.get',
]);

/**
 * Query parameters that may be passed through to the upstream API. Names are
 * forwarded unchanged: search uses `q`, autocomplete uses `query`, so renaming
 * them here would silently break the catalog.
 */
const ALLOWED_PARAMS = new Set([
  '__call',
  '_format',
  '_marker',
  'cc',
  'p',
  'n',
  'q',
  'query',
  'listid',
  'pids',
  'includeMetaTags',
]);

const RATE_WINDOW_MS = 60 * 1000;
const RATE_MAX_REQUESTS = 120;
const rateBuckets = new Map();

function clientKey(req) {
  const forwarded = req.headers['x-forwarded-for'];
  const ip = Array.isArray(forwarded)
    ? forwarded[0]
    : (forwarded || '').split(',')[0].trim();
  return ip || req.socket?.remoteAddress || 'unknown';
}

/** Sliding-window counter kept in memory; each warm instance enforces its own. */
function isRateLimited(key) {
  const now = Date.now();
  const bucket = rateBuckets.get(key);

  if (!bucket || now - bucket.start >= RATE_WINDOW_MS) {
    // Keep the map from growing without bound on a long-lived instance.
    if (rateBuckets.size > 2000) rateBuckets.clear();
    rateBuckets.set(key, { start: now, count: 1 });
    return false;
  }

  bucket.count += 1;
  return bucket.count > RATE_MAX_REQUESTS;
}

/** Copies only allow-listed parameters, dropping anything unrecognised. */
function buildParams(query) {
  const params = new URLSearchParams();
  const incoming = query || {};

  for (const key of Object.keys(incoming)) {
    if (!ALLOWED_PARAMS.has(key)) continue;
    const value = incoming[key];
    if (Array.isArray(value)) {
      for (const item of value) params.append(key, String(item));
    } else if (value !== undefined && value !== null) {
      params.append(key, String(value));
    }
  }

  // Force the shape the Flutter parser expects, whatever the caller sent.
  params.set('_format', 'json');
  params.set('_marker', '0');
  if (!params.has('cc')) params.set('cc', 'in');

  // Bound paging so one caller cannot ask for a huge page or a deep offset.
  const page = Number.parseInt(params.get('p') ?? '1', 10);
  params.set('p', String(Number.isFinite(page) && page > 0 && page < 500 ? page : 1));
  const limit = Number.parseInt(params.get('n') ?? '40', 10);
  params.set('n', String(Number.isFinite(limit) && limit > 0 && limit <= 50 ? limit : 40));

  return params;
}

module.exports = async function handler(req, res) {
  try {
    if (req.method !== 'GET' && req.method !== 'HEAD') {
      res.setHeader('Allow', 'GET, HEAD');
      res.status(405).json({ error: 'method_not_allowed' });
      return;
    }

    if (isRateLimited(clientKey(req))) {
      res.setHeader('Retry-After', '60');
      res.status(429).json({
        error: 'rate_limited',
        message: 'Too many catalog requests, try again in a minute.',
      });
      return;
    }

    const incoming = req.query || {};
    const call = String(incoming.__call ?? '');
    if (!ALLOWED_CALLS.has(call)) {
      res.status(400).json({
        error: 'unsupported_call',
        message: 'Only search.getResults, song.getDetails, playlist.getDetails and autocomplete.get are proxied.',
      });
      return;
    }

    const params = buildParams(incoming);
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), UPSTREAM_TIMEOUT_MS);

    let upstream;
    try {
      upstream = await fetch(`${UPSTREAM}?${params.toString()}`, {
        headers: UPSTREAM_HEADERS,
        signal: controller.signal,
      });
    } finally {
      clearTimeout(timer);
    }

    const body = await upstream.text();

    res.status(upstream.status);
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.setHeader('Cache-Control', 'public, s-maxage=300, stale-while-revalidate=600');
    res.send(body);
  } catch (error) {
    const timedOut = error && error.name === 'AbortError';
    res.status(timedOut ? 504 : 502).json({
      error: timedOut ? 'upstream_timeout' : 'upstream_unreachable',
      message: String((error && error.message) || error),
    });
  }
};
