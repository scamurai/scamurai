import { createHash, timingSafeEqual } from 'node:crypto';
import { createServer } from 'node:http';
import { BadUrlError } from './reputation.mjs';
import { reportHostname } from './reports.mjs';

const MAX_BODY_BYTES = 8 * 1024;

/**
 * The HTTP API:
 *
 *   POST /check   {"hostname": "pay.example.com"}
 *     200 {verdict, source, reason, cacheSeconds}
 *     400 for anything other than a single hostname field
 *     401 when CLIENT_TOKEN is set and the X-Client-Token header differs
 *   POST /report  {"hostname": "example.com"} (Worker only)
 *     200 {"ok": true} after storage, 429 when rate limited
 *   GET  /health  200 {"ok": true}
 *
 * Never log submitted URLs or hostnames.
 */
export function createApp({ checker, reports, clientToken = '', log = console.log }) {
  const tokenHash = clientToken ? hash(clientToken) : null;
  return createServer({ requestTimeout: 5000, headersTimeout: 5000 }, async (req, res) => {
    const started = Date.now();
    const send = (status, body) => {
      res.writeHead(status, {
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
      });
      res.end(JSON.stringify(body));
    };
    try {
      const { pathname, search } = new URL(req.url, 'http://localhost');
      if (pathname === '/health' && req.method === 'GET') {
        return send(200, { ok: true });
      }
      const reporting = pathname === '/report';
      if (!reporting && pathname !== '/check') return send(404, { error: 'not found' });
      if (req.method !== 'POST') {
        res.setHeader('allow', 'POST');
        return send(405, { error: 'use POST' });
      }
      if (search) return send(400, { error: 'send data in the body only' });
      if (tokenHash && !timingSafeEqual(tokenHash, hash(req.headers['x-client-token']))) {
        return send(401, { error: 'missing or wrong X-Client-Token' });
      }
      if (reporting) {
        if (!reports) return send(503, { error: 'reporting unavailable' });
        const key = req.headers['cf-connecting-ip'] ?? 'local';
        if (!(await reports.allow(key))) return send(429, { error: 'too many requests' });
      }
      if (req.headers['content-type']?.split(';')[0].trim().toLowerCase() !==
          'application/json') {
        return send(415, { error: 'use application/json' });
      }
      if (Number(req.headers['content-length']) > MAX_BODY_BYTES) {
        req.resume();
        return send(413, { error: 'body too large' });
      }

      const body = await readBody(req);
      if (reporting) {
        const hostname = reportHostname(body);
        if (!hostname) return send(400, { error: 'expected a hostname only' });
        await reports.record(hostname);
        return send(200, { ok: true });
      }

      let input;
      try {
        // A hostname cannot contain a comma. Reject duplicate fields before
        // JSON.parse silently discards earlier values of the same key.
        if (body.includes(',')) throw new BadUrlError();
        const parsed = JSON.parse(body);
        if (typeof parsed?.hostname !== 'string' || Object.keys(parsed).length !== 1) {
          throw new BadUrlError();
        }
        input = parsed.hostname;
      } catch {
        return send(400, { error: 'expected a hostname only' });
      }

      const decision = await checker.check(input);
      send(200, decision);
      log(
        JSON.stringify({
          verdict: decision.verdict,
          source: decision.source,
          ms: Date.now() - started,
        }),
      );
    } catch (error) {
      if (error instanceof BadUrlError) return send(400, { error: 'expected a hostname only' });
      if (error instanceof BodyTooLargeError) return send(413, { error: 'body too large' });
      log(JSON.stringify({ error: 'internal error' }));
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

function hash(token) {
  return createHash('sha256').update(typeof token === 'string' ? token : '').digest();
}
