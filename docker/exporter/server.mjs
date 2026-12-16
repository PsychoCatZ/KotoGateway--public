import { createServer } from 'node:http';
import { mkdir, rename, rm, writeFile } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';

const directory = '/data/export/inbox';
const maxBytes = 256 * 1024;

function respond(response, status, body) {
  response.writeHead(status, { 'content-type': 'application/json' });
  response.end(JSON.stringify(body));
}

createServer(async (request, response) => {
  if (request.method === 'GET' && request.url === '/health') {
    return respond(response, 200, { ok: true });
  }
  const id = /^\/cards\/([1-9][0-9]{0,18})$/.exec(request.url)?.[1];
  if (request.method !== 'PUT' || !id) {
    return respond(response, 404, { ok: false });
  }
  if (Number(request.headers['content-length']) > maxBytes) {
    request.resume();
    return respond(response, 413, { ok: false });
  }

  const temporary = `${directory}/.${id}.${randomUUID()}.tmp`;
  try {
    let size = 0;
    const chunks = [];
    for await (const chunk of request.iterator({ destroyOnReturn: false })) {
      size += chunk.length;
      if (size > maxBytes) {
        request.resume();
        return respond(response, 413, { ok: false });
      }
      chunks.push(chunk);
    }
    await mkdir(directory, { recursive: true });
    await writeFile(temporary, Buffer.concat(chunks), { flag: 'wx' });
    await rename(temporary, `${directory}/${id}.md`);
    return respond(response, 200, { ok: true });
  } catch {
    return respond(response, 503, { ok: false });
  } finally {
    await rm(temporary, { force: true }).catch(() => {});
  }
}).listen(8080, '0.0.0.0');
