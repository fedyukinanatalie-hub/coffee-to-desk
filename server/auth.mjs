import {createHash, createHmac, randomBytes, timingSafeEqual} from 'node:crypto';

const SESSION = '__Host-coffee-session';
const FLOW = '__Host-coffee-flow';
const FLOW_TTL = 5 * 60_000;
const SESSION_TTL = 8 * 60 * 60_000;
const opaque = () => randomBytes(32).toString('base64url');
const digest = value => createHash('sha256').update(value).digest('hex');
const equal = (a, b) => {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  const left = Buffer.from(a), right = Buffer.from(b);
  return left.length === right.length && timingSafeEqual(left, right);
};
const cookie = (name, value, age) => `${name}=${value}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=${age}`;
function cookies(req) {
  const result = {};
  for (const part of (req.headers.cookie || '').split(';')) {
    const i = part.indexOf('=');
    if (i > 0) {
      const name = part.slice(0, i).trim();
      // Reject ambiguity instead of selecting among duplicate security cookies.
      result[name] = Object.hasOwn(result, name) ? null : part.slice(i + 1).trim();
    }
  }
  return result;
}
export function configuration(env = process.env) {
  let origin;
  try {
    const url = new URL(env.AUTH_PUBLIC_ORIGIN);
    if (url.protocol === 'https:' && url.username === '' && url.password === '' && url.pathname === '/' && !url.search && !url.hash) origin = url.origin;
  } catch {}
  const clientId = env.YANDEX_CLIENT_ID;
  const identityKey = env.AUTH_IDENTITY_KEY;
  const enabled = env.AUTH_ENABLED === 'true' && Boolean(origin && /^[a-zA-Z0-9_-]{8,128}$/.test(clientId || '') && identityKey?.length >= 32);
  return {enabled, origin, clientId, identityKey};
}

/** A bounded, process-local development auth service. No durable production store. */
export function createAuthHandler({config = configuration(), fetchImpl = fetch, now = Date.now, capacity = 1000} = {}) {
  const flows = new Map(), sessions = new Map();
  function prune() {
    for (const map of [flows, sessions]) for (const [key, value] of map) if (value.expires <= now()) map.delete(key);
  }
  function send(res, status, body, extra = {}) {
    res.writeHead(status, {'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', 'Pragma': 'no-cache', 'Referrer-Policy': 'no-referrer', 'X-Content-Type-Options': 'nosniff', ...extra});
    res.end(JSON.stringify(body));
  }
  async function providerJson(url, options) {
    const response = await fetchImpl(url, {...options, redirect: 'error', signal: AbortSignal.timeout(8000)});
    if (!response.ok) throw new Error('provider_error');
    const text = await response.text();
    if (text.length > 64_000) throw new Error('provider_error');
    return JSON.parse(text);
  }
  return async function handler(req, res) {
    prune();
    const url = new URL(req.url, 'http://localhost');
    const jar = cookies(req);
    const path = url.pathname;
    if (path === '/health' && req.method === 'GET') return send(res, 200, {status: 'ok', auth: config.enabled ? 'configured-development' : 'disabled', storage: 'process-memory'});
    if (!config.enabled) return send(res, 503, {error: 'auth_not_configured'});
    if (req.method === 'POST' && req.headers.origin !== config.origin) return send(res, 403, {error: 'origin_not_allowed'});
    if (path === '/auth/yandex/start' && req.method === 'POST') {
      if (flows.size >= capacity) return send(res, 429, {error: 'try_again_later'});
      if (jar[FLOW]) flows.delete(digest(jar[FLOW]));
      const flowId = opaque(), state = opaque(), verifier = opaque();
      flows.set(digest(flowId), {state, verifier, expires: now() + FLOW_TTL});
      const auth = new URL('https://oauth.yandex.ru/authorize');
      auth.search = new URLSearchParams({response_type: 'code', client_id: config.clientId, redirect_uri: `${config.origin}/auth/yandex/callback`, state, code_challenge: createHash('sha256').update(verifier).digest('base64url'), code_challenge_method: 'S256'}).toString();
      // Register an app with no optional profile permissions. Never request phone/name/email.
      return send(res, 200, {authorizeUrl: auth.href}, {'Set-Cookie': cookie(FLOW, flowId, FLOW_TTL / 1000)});
    }
    if (path === '/auth/yandex/callback' && req.method === 'GET') {
      const flowKey = jar[FLOW] ? digest(jar[FLOW]) : null;
      const flow = flows.get(flowKey);
      const clearFlow = cookie(FLOW, '', 0);
      if (!flow || url.searchParams.getAll('state').length !== 1 || !equal(flow.state, url.searchParams.get('state'))) return send(res, 400, {error: 'invalid_auth_attempt'});
      flows.delete(flowKey); // One attempt, including denied or failed provider responses.
      if (url.searchParams.has('error')) return send(res, 400, {error: 'authorization_denied'}, {'Set-Cookie': clearFlow});
      const code = url.searchParams.get('code');
      if (!code || code.length > 2048 || url.searchParams.getAll('code').length !== 1) return send(res, 400, {error: 'invalid_auth_attempt'}, {'Set-Cookie': clearFlow});
      if (sessions.size >= capacity) return send(res, 429, {error: 'try_again_later'}, {'Set-Cookie': clearFlow});
      try {
        const token = await providerJson('https://oauth.yandex.ru/token', {method: 'POST', headers: {'Content-Type': 'application/x-www-form-urlencoded'}, body: new URLSearchParams({grant_type: 'authorization_code', client_id: config.clientId, code, code_verifier: flow.verifier})});
        if (typeof token.access_token !== 'string' || !token.access_token || token.access_token.length > 8192) throw new Error('provider_error');
        const profile = await providerJson('https://login.yandex.ru/info?format=json', {headers: {Authorization: `OAuth ${token.access_token}`}});
        if (typeof profile.id !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(profile.id) || profile.client_id !== config.clientId) throw new Error('provider_error');
        if (sessions.size >= capacity) return send(res, 429, {error: 'try_again_later'}, {'Set-Cookie': clearFlow});
        const subject = createHmac('sha256', config.identityKey).update(`yandex:${profile.id}`).digest('hex');
        if (jar[SESSION]) sessions.delete(digest(jar[SESSION]));
        const sessionId = opaque();
        sessions.set(digest(sessionId), {subject, expires: now() + SESSION_TTL});
        // Provider response and OAuth token remain ephemeral and never go to the client/store.
        return send(res, 303, {status: 'signed_in'}, {Location: `${config.origin}/`, 'Set-Cookie': [clearFlow, cookie(SESSION, sessionId, SESSION_TTL / 1000)]});
      } catch {
        return send(res, 502, {error: 'identity_provider_unavailable'}, {'Set-Cookie': clearFlow});
      }
    }
    if (path === '/me' && req.method === 'GET') {
      const session = jar[SESSION] ? sessions.get(digest(jar[SESSION])) : null;
      if (!session) return send(res, 401, {error: 'not_authenticated'});
      return send(res, 200, {id: session.subject, expiresAt: session.expires});
    }
    if (path === '/session/logout' && req.method === 'POST') {
      if (jar[SESSION]) sessions.delete(digest(jar[SESSION]));
      return send(res, 200, {status: 'signed_out'}, {'Set-Cookie': cookie(SESSION, '', 0)});
    }
    return send(res, 404, {error: 'not_found'});
  };
}
