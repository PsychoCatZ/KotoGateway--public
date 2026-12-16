import { createServer } from 'node:http';
import { mkdir, rename, rm, writeFile } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';

const directory = '/data/export/inbox';
const maxBytes = 256 * 1024;
const pageTextLimit = 12_000;

function publicPage(value) {
  if (typeof value !== 'string' || value.length > 2048) return null;
  try {
    const url = new URL(value);
    if (!['https:', 'http:'].includes(url.protocol) || url.username || url.password || url.port || url.search) return null;
    if (!/^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,63}$/i.test(url.hostname)) return null;
    if (/\.(?:localhost|local|internal|test|invalid|example|onion|lan|home|corp)$/i.test(url.hostname)) return null;
    if (/(?:^|\/)(?:login|signin|reset-password|invite|auth|oauth|share-token)(?:\/|$)/i.test(url.pathname)) return null;
    url.hash = '';
    return url.href;
  } catch {
    return null;
  }
}

async function readPage(value) {
  const url = publicPage(value);
  if (!url) return { url: String(value).slice(0, 2048), status: 'skipped' };
  try {
    const response = await fetch('https://r.jina.ai/' + url, {
      headers: { Accept: 'application/json' },
      redirect: 'error',
      signal: AbortSignal.timeout(7_000),
    });
    if (!response.ok || !response.body) {
      await response.body?.cancel();
      return { url, status: 'failed' };
    }

    const decoder = new TextDecoder();
    let json = '';
    let bytes = 0;
    for await (const chunk of response.body) {
      bytes += chunk.length;
      if (bytes > 192 * 1024) return { url, status: 'failed' };
      json += decoder.decode(chunk, { stream: true });
    }
    const { data } = JSON.parse(json + decoder.decode());
    const content = typeof data?.content === 'string' ? data.content.replaceAll('\0', '').trim() : '';
    if (
      !content ||
      (typeof data.httpStatus === 'number' && (data.httpStatus < 200 || data.httpStatus >= 300))
    ) return { url, status: 'failed' };
    return {
      url,
      status: 'ok',
      title: typeof data.title === 'string' ? data.title.replaceAll('\0', '').trim().slice(0, 200) : '',
      content: content.slice(0, pageTextLimit),
      truncated: content.length > pageTextLimit,
    };
  } catch {
    return { url, status: 'failed' };
  }
}

async function readPages(request, response) {
  try {
    let bytes = 0;
    const chunks = [];
    for await (const chunk of request.iterator({ destroyOnReturn: false })) {
      bytes += chunk.length;
      if (bytes > 8192) {
        request.resume();
        return respond(response, 413, { ok: false });
      }
      chunks.push(chunk);
    }
    const { urls } = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    if (!Array.isArray(urls) || urls.some(url => typeof url !== 'string')) {
      return respond(response, 400, { ok: false });
    }
    const pages = await Promise.all([...new Set(urls)].slice(0, 2).map(readPage));
    return respond(response, 200, { ok: true, pages });
  } catch {
    return respond(response, 400, { ok: false });
  }
}

function respond(response, status, body) {
  response.writeHead(status, { 'content-type': 'application/json' });
  response.end(JSON.stringify(body));
}

createServer(async (request, response) => {
  if (request.method === 'GET' && request.url === '/health') {
    return respond(response, 200, { ok: true });
  }
  if (request.method === 'POST' && request.url === '/read-pages') {
    return readPages(request, response);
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
