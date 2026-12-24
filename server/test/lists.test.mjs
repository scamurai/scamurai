import assert from 'node:assert/strict';
import { generateKeyPairSync, sign } from 'node:crypto';
import { test } from 'node:test';
import { readList, signList } from '../scripts/sign-list.mjs';
import { listResponse, publishList } from '../src/lists.mjs';

const url = 'https://worker.example/lists/v1';
const source = readList();
const { privateKey, publicKey } = generateKeyPairSync('ed25519');
const pem = privateKey.export({ format: 'pem', type: 'pkcs8' });
const key = Buffer.from(publicKey.export({ format: 'jwk' }).x, 'base64url').toString('base64');
const body = signList(source, pem, key);

function setup() {
  const rows = new Map();
  const kv = { get: (id) => rows.get(id), put: (id, next) => rows.set(id, next) };
  const store = {
    current: () => rows.get('current'),
    publish: (next) => publishList(kv, next),
  };
  const env = {
    LIST_PUBLIC_KEY: key,
    LISTS: { getByName: () => store },
    LIST_RATE_LIMIT: { limit: () => ({ success: true }) },
  };
  const get = () => listResponse(new Request(url), env);
  const put = (data, options = {}) => listResponse(new Request(url, {
    method: 'PUT', body: data, headers: { 'content-type': 'application/json' }, ...options,
  }), env);
  return { env, get, put, store };
}

test('GET serves the exact signed file, accepting only newer versions or identical retries', async () => {
  const { get, put } = setup();
  assert.equal((await get()).status, 404);
  assert.equal((await put(body)).status, 200);
  assert.equal((await put(body)).status, 200);
  const changed = { ...source, blockedDomains: ['new.example'] };
  assert.equal((await put(signList(changed, pem, key))).status, 409);
  const next = signList({ ...changed, version: source.version + 1 }, pem, key);
  assert.equal((await put(next)).status, 200);
  assert.equal((await put(body)).status, 409);
  const response = await get();
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('cache-control'), 'no-store');
  assert.equal(await response.text(), next);
});

test('a forged version, malformed data or extra unsigned fields leave the current file intact', async () => {
  const { get, put } = setup();
  await put(body);
  const envelope = JSON.parse(body);
  const next = JSON.parse(signList({ ...source, version: source.version + 1 }, pem, key));
  for (const invalid of [
    '{', 'null',
    JSON.stringify({ ...next, signature: envelope.signature }),
    JSON.stringify({ ...next, signature: Buffer.alloc(64).toString('base64') }),
    JSON.stringify({ ...next, payload: next.payload + ' ' }),
    JSON.stringify({ ...next, sender: 'private' }),
    '{"payload":"private",' + JSON.stringify(next).slice(1),
  ]) {
    assert.equal((await put(invalid)).status, 400);
  }
  assert.equal(await (await get()).text(), body);
});

test('even a signed file requires a positive integer version and both lists', async () => {
  const { get, put } = setup();
  for (const value of [
    { ...source, version: 0 },
    { ...source, version: 1.5 },
    { ...source, version: Number.MAX_SAFE_INTEGER + 1 },
    { ...source, trustedSenders: undefined },
    { ...source, blockedDomains: {} },
  ]) {
    const bytes = Buffer.from(JSON.stringify(value));
    const invalid = JSON.stringify({
      payload: bytes.toString('base64'),
      signature: sign(null, bytes, privateKey).toString('base64'),
    });
    assert.equal((await put(invalid)).status, 400);
  }
  assert.equal((await get()).status, 404);
});

test('rejects queries, wrong methods and formats, oversized headers and oversized streams', async () => {
  const { env, put, get } = setup();
  assert.equal((await listResponse(new Request(url + '?text=private'), env)).status, 400);
  assert.equal((await put(body, { method: 'POST' })).status, 405);
  assert.equal((await put(body, { headers: { 'content-type': 'text/plain' } })).status, 415);
  assert.equal((await put(body, {
    headers: { 'content-type': 'application/json', 'content-length': '262145' },
  })).status, 413);
  const stream = new ReadableStream({
    start(controller) {
      controller.enqueue(new Uint8Array(262144));
      controller.enqueue(new Uint8Array(1));
      controller.close();
    },
  });
  assert.equal((await put(stream, { duplex: 'half' })).status, 413);
  assert.equal((await get()).status, 404);
});

test('rate limits apply only to PUT and missing configuration fails closed', async () => {
  const { get, put, env } = setup();
  await put(body);
  env.LIST_RATE_LIMIT.limit = () => ({ success: false });
  assert.equal((await put(body)).status, 429);
  delete env.LIST_RATE_LIMIT;
  assert.equal((await put(body)).status, 503);
  assert.equal((await get()).status, 200);
  delete env.LIST_PUBLIC_KEY;
  assert.equal((await get()).status, 503);
  assert.equal((await put(body)).status, 503);
});

test('a storage failure returns no data and does not acknowledge publication', async () => {
  const { store, put } = setup();
  store.publish = () => { throw new Error('private details'); };
  const response = await put(body);
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { error: 'list unavailable' });
});
