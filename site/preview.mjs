import { createServer } from 'node:http';
import { readFile, stat } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../site-dist/', import.meta.url));
const port = Number(process.argv[2] || 8767);
if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error('Invalid preview port.');
await stat(path.join(root, 'en/index.html'));

const types = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.webp': 'image/webp', '.xml': 'application/xml; charset=utf-8',
};
const config = await readFile(path.join(root, '_headers'), 'utf8');
const redirects = new Map((await readFile(path.join(root, '_redirects'), 'utf8'))
  .split(/\r?\n/).filter(line => line.startsWith('/')).map(line => {
    const [from, to, status] = line.trim().split(/\s+/);
    return [from, { to, status: Number(status) }];
  }));
const headers = Object.fromEntries([...config.split(/\r?\n\S/)[0].matchAll(/^\s+([^:\n]+): (.+)$/gm)]
  .map(([, name, value]) => [name, value.replace(/; upgrade-insecure-requests$/, '')]));

createServer(async (request, response) => {
  if (!['GET', 'HEAD'].includes(request.method)) {
    response.writeHead(405, { Allow: 'GET, HEAD' }).end();
    return;
  }
  const url = new URL(request.url, 'http://127.0.0.1');
  const route = url.pathname;
  const redirect = redirects.get(route);
  if (redirect) {
    response.writeHead(redirect.status, { Location: redirect.to + url.search }).end();
    return;
  }
  const allowed = /^\/(?:[a-z0-9_-]+\/)*[a-z0-9_-]*(?:\.[a-z0-9]+)?$/i.test(route);
  let name = route.slice(1);
  if (route.endsWith('/')) name += 'index.html';
  else if (!path.posix.extname(name)) name += '.html';
  let bytes;
  if (allowed && !name.startsWith('_')) {
    try { bytes = await readFile(path.join(root, name)); }
    catch (error) {
      if (!['ENOENT', 'EISDIR'].includes(error.code)) {
        response.writeHead(500).end();
        return;
      }
    }
  }
  const status = bytes ? 200 : 404;
  if (!bytes) {
    const locale = route.match(/^\/(en|fr|de|es|ru|ja|zh)\//)?.[1];
    name = locale ? `${locale}/404.html` : '404.html';
    bytes = await readFile(path.join(root, name));
  }
  response.writeHead(status, { ...headers, 'Cache-Control': 'no-store',
    'Content-Type': types[path.extname(name)] || 'text/plain; charset=utf-8',
    'Content-Length': bytes.length });
  response.end(request.method === 'HEAD' ? undefined : bytes);
}).listen(port, '127.0.0.1', () => {
  console.log(`Prévisualisation locale : http://127.0.0.1:${port}/fr/`);
});
