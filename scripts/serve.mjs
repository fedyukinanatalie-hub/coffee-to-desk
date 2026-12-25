import http from 'node:http';
import {readFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
const root = fileURLToPath(new URL('../client/', import.meta.url));
const types = {'.html':'text/html; charset=utf-8','.css':'text/css; charset=utf-8','.js':'text/javascript; charset=utf-8','.svg':'image/svg+xml','.jpg':'image/jpeg'};
const portArg = process.argv.indexOf('--port');
const hostArg = process.argv.indexOf('--host');
const port = Number(portArg >= 0 ? process.argv[portArg + 1] : process.env.PORT || 3000);
const host = hostArg >= 0 ? process.argv[hostArg + 1] : '127.0.0.1';
http.createServer(async (req, res) => {
  try {
    const pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
    if (pathname === '/__qa/mobile') {res.writeHead(200, {'Content-Type':'text/html; charset=utf-8'});res.end(await readFile(new URL('../tests/mobile.html', import.meta.url)));return;}
    if (pathname === '/courier') {res.writeHead(308, {Location:'/courier/'}).end();return;}
    const relative = pathname === '/' || pathname === '/courier/' ? pathname + 'index.html' : pathname;
    const file = path.resolve(root, '.' + relative);
    if (!file.startsWith(root)) {res.writeHead(403).end();return;}
    const data = await readFile(file);
    res.writeHead(200, {'Content-Type': types[path.extname(file)] || 'application/octet-stream', 'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Content-Security-Policy':"default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'self' https://chatgpt.com"});
    res.end(data);
  } catch {res.writeHead(404).end('Not found');}
}).listen(port, host, () => console.log(`Coffee demo: http://${host}:${port}`));
