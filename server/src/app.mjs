import { createServer } from 'node:http';
import { BadUrlError } from './reputation.mjs';

const MAX_BODY_BYTES = 8 * 1024;

/**
 * The HTTP API:
 *
 *   POST /check   {"url": "https://example.com/a"}
 *   GET  /check?url=https%3A%2F%2Fexample.com%2Fa
 *     200 {"verdict": "safe"|"malicious"|"unknown", "source": ..., "cacheSeconds": n}
 *     400 {"error": ...} when the url is missing or not an http(s) link
 *     401 when CLIENT_TOKEN is set and the X-Client-Token header differs
 *   GET  /health  200 {"ok": true}
 *
 * Only the URL is received; message text never reaches the server. The URL
 * is never logged: it can hold personal codes. Only its host is.
 */
export function createApp({ checker, clientToken = '', log = console.log }) {
  return createServer(async (req, res) => {
    const started = Date.now();
    const send = (status, body) => {
      res.writeHead(status, {
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
      });
      res.end(JSON.stringify(body));
    };
    try {
      const { pathname, searchParams } = new URL(req.url, 'http://localhost');
      if (pathname === '/health' && req.method === 'GET') {
        return send(200, { ok: true });
      }
      if (pathname !== '/check') return send(404, { error: 'not found' });
      if (req.method !== 'GET' && req.method !== 'POST') {
        return send(405, { error: 'use GET or POST' });
      }
      if (clientToken && req.headers['x-client-token'] !== clientToken) {
        return send(401, { error: 'missing or wrong X-Client-Token' });
      }

      let input = searchParams.get('url');
      if (req.method === 'POST') {
        const body = await readBody(req);
        try {
          input = JSON.parse(body)?.url;
        } catch {
          return send(400, { error: 'body must be JSON: {"url": "..."}' });
        }
      }
      if (input == null) return send(400, { error: 'url is missing' });

      const decision = await checker.check(input);
      send(200, decision);
      log(
        JSON.stringify({
          host: safeHost(input),
          verdict: decision.verdict,
          source: decision.source,
          ms: Date.now() - started,
        }),
      );
    } catch (error) {
      if (error instanceof BadUrlError) return send(400, { error: error.message });
      if (error instanceof BodyTooLargeError) return send(413, { error: 'body too large' });
      log(JSON.stringify({ error: String(error) }));
      send(500, { error: 'internal error' });
    }
  });
}

class BodyTooLargeError extends Error {}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        // Stop keeping the body but let it drain, so the 413 still arrives.
        req.removeAllListeners('data');
        req.resume();
        reject(new BodyTooLargeError());
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function safeHost(input) {
  try {
    return new URL(/^[a-z][a-z0-9+.-]*:/i.test(input) ? input : `https://${input}`)
      .hostname;
  } catch {
    return null;
  }
}
