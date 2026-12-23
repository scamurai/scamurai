import { Buffer } from 'node:buffer';

const MAX_BYTES = 262144;
const headers = { 'cache-control': 'no-store', 'content-type': 'application/json' };

// The Durable Object runs the comparison and write together, with no await
// between them. Retrying an acknowledged version must not change its contents.
export function publishList(kv, next) {
  const current = kv.get('current');
  if (current && next.version <= current.version) {
    return next.body === current.body && next.key === current.key;
  }
  kv.put('current', next);
  return true;
}

async function readList(request) {
  if (Number(request.headers.get('content-length')) > MAX_BYTES) return null;
  const buffer = Buffer.alloc(MAX_BYTES);
  let count = 0;
  for await (const chunk of request.body ?? []) {
    if (count + chunk.length > MAX_BYTES) return null;
    buffer.set(chunk, count);
    count += chunk.length;
  }
  return buffer.toString('utf8', 0, count);
}

function decode(value) {
  if (typeof value !== 'string') throw new Error('expected base64');
  const bytes = Buffer.from(value, 'base64');
  if (bytes.toString('base64') !== value) throw new Error('invalid base64');
  return bytes;
}

async function verifiedVersion(body, key) {
  try {
    const { payload, signature } = JSON.parse(body);
    // Only the payload is signed. Reject extra or duplicate unsigned fields
    // so a public PUT can never add arbitrary data to the hosted file.
    if (body !== JSON.stringify({ payload, signature })) return null;
    const bytes = decode(payload);
    const proof = decode(signature);
    if (proof.length !== 64 || !await crypto.subtle.verify('Ed25519', key, proof, bytes)) {
      return null;
    }
    const { version, blockedDomains, trustedSenders } = JSON.parse(
      new TextDecoder('utf-8', { fatal: true }).decode(bytes),
    );
    if (!Number.isSafeInteger(version) || version < 1 ||
        !Array.isArray(blockedDomains) || !Array.isArray(trustedSenders)) return null;
    return version;
  } catch {
    return null;
  }
}

export async function listResponse(request, env) {
  const error = (status, message) => Response.json({ error: message }, { status, headers });
  if (request.url.includes('?')) return error(400, 'query not allowed');
  if (!env.LIST_PUBLIC_KEY || !env.LISTS) return error(503, 'list unavailable');
  try {
    const store = env.LISTS.getByName('lists');
    if (request.method === 'GET') {
      const current = await store.current();
      if (current?.key !== env.LIST_PUBLIC_KEY) return error(404, 'no list published');
      return new Response(current.body, { headers });
    }
    if (request.method !== 'PUT') return error(405, 'use GET or PUT');
    if (!env.LIST_RATE_LIMIT) return error(503, 'publishing unavailable');
    const ip = request.headers.get('cf-connecting-ip') ?? 'local';
    if (!(await env.LIST_RATE_LIMIT.limit({ key: ip })).success) {
      return error(429, 'too many requests');
    }
    const type = request.headers.get('content-type')?.split(';')[0].trim().toLowerCase();
    if (type !== 'application/json') return error(415, 'use application/json');
    const body = await readList(request);
    if (body === null) return error(413, 'body too large');
    const key = await crypto.subtle.importKey(
      'raw', decode(env.LIST_PUBLIC_KEY), 'Ed25519', false, ['verify'],
    );
    const version = await verifiedVersion(body, key);
    if (version === null) return error(400, 'invalid signed list');
    const accepted = await store.publish({ version, key: env.LIST_PUBLIC_KEY, body });
    if (!accepted) return error(409, 'publish a higher version');
    return Response.json({ version }, { headers });
  } catch {
    return error(503, 'list unavailable');
  }
}
