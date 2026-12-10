import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';

const files = new Map([
  ['/', ['index.html', 'text/html']],
  ['/style.css', ['style.css', 'text/css']],
  ['/app.mjs', ['app.mjs', 'text/javascript']],
  ['/audio-lab.mjs', ['audio-lab.mjs', 'text/javascript']],
  ['/capture-worklet.js', ['capture-worklet.js', 'text/javascript']],
]);

export async function serve(port) {
  const server = createServer(async (request, response) => {
    const file = files.get(request.url);
    if (request.headers.host !== '127.0.0.1:' + server.address().port ||
        request.method !== 'GET' || !file) {
      response.writeHead(404).end();
      return;
    }
    try {
      const bytes = await readFile(new URL(file[0], import.meta.url));
      response.writeHead(200, {
        'Content-Type': file[1] + '; charset=utf-8',
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
        'Content-Security-Policy': "default-src 'none'; script-src 'self'; style-src 'self'; worker-src 'self'; connect-src 'self'; media-src 'self' blob:; base-uri 'none'; frame-ancestors 'none'",
        'Permissions-Policy': 'microphone=(self), speaker-selection=(self), camera=()',
      }).end(bytes);
    } catch {
      response.writeHead(500).end();
    }
  });
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, '127.0.0.1', resolve);
  });
  return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const server = await serve(Number(process.argv[2] ?? 8765));
  console.log('Chrome 音频台架 http://127.0.0.1:' + server.address().port);
}
