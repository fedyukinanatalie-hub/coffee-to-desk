import {createServer} from 'node:http';
import {configuration, createAuthHandler} from './auth.mjs';
const config = configuration();
const handler = createAuthHandler({config});
const server = createServer((req, res) => {
  Promise.resolve(handler(req, res)).catch(() => {
    if (!res.headersSent) res.writeHead(500, {'Content-Type': 'application/json', 'Cache-Control': 'no-store'});
    res.end('{"error":"internal_error"}');
  });
});
server.requestTimeout = 15_000;
server.headersTimeout = 10_000;
server.listen(Number(process.env.AUTH_PORT || 3001), '127.0.0.1', () => {
  console.log(`Auth source service listening on loopback; authentication ${config.enabled ? 'configured (development only)' : 'disabled'}`);
});
