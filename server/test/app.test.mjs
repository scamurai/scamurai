import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { createApp } from '../src/app.mjs';
import { ReputationChecker } from '../src/reputation.mjs';

let server;
let base;
const logs = [];
const lookups = [];

before(async () => {
  const checker = new ReputationChecker({
    lookup: async (host) => {
      lookups.push(host);
      return { listed: host === 'bad.example', cacheSeconds: 300 };
    },
    registration: async (domain) => {
      lookups.push(domain);
      if (domain === 'young.example') return Date.now() - 86_400_000;
      return Date.UTC(2000, 0, 1);
    },
    trustedDomains: ['gov.il'],
  });
  server = createApp({ checker, clientToken: 'secret', log: (l) => logs.push(l) });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

after(() => server.close());

const headers = { 'x-client-token': 'secret', 'content-type': 'application/json' };

async function post(body, extra = headers, path = '/check') {
  const res = await fetch(base + path, {
    method: 'POST',
    headers: extra,
    body: typeof body === 'string' ? body : JSON.stringify(body),
  });
  return { status: res.status, body: await res.json() };
}

test('POST /check returns a verdict, source and reason for a hostname', async () => {
  for (const [hostname, verdict] of [
    ['bad.example', 'malicious'],
    ['www.gov.il', 'safe'],
    ['young.example', 'suspicious'],
    ['unlisted.example', 'unknown'],
  ]) {
    const { status, body } = await post({ hostname });
    assert.equal(status, 200);
    assert.equal(body.verdict, verdict, hostname);
    assert.match(body.source, /\S/);
    assert.match(body.reason, /\S/);
    assert.ok(Number.isInteger(body.cacheSeconds) && body.cacheSeconds >= 0);
    if (verdict === 'malicious') assert.equal(body.source, 'safe-browsing');
  }
});

test('POST /check rejects anything except one bare hostname before lookup', async () => {
  lookups.length = 0;
  const valid = { hostname: 'pay2.example' };
  for (const input of [
    'not json', '"pay2.example"', null, {}, [valid], { url: 'https://pay2.example/pay' },
    { ...valid, url: 'pay2.example' }, { ...valid, sms: 'private' },
    { ...valid, sender: '0501234567' },
    '{"hostname":"private text","hostname":"pay2.example"}',
    '{"hostname":"pay2.example","hostname":"pay2.example"}',
  ]) {
    assert.equal((await post(input)).status, 400, JSON.stringify(input));
  }
  for (const hostname of [
    null, 12345, ['pay2.example'], '', '0501234567', '+972501234567',
    'visit pay2.example', 'https://pay2.example', 'user:secret@pay2.example',
    'pay2.example/', 'pay2.example/pay', 'pay2.example?code=1234',
    'pay2.example#secret', 'pay2.example:443', '127.0.0.1', '[::1]',
    'localhost', 'host.local', 'pay2..example', '-pay2.example', 'pay2.123',
    'a'.repeat(64) + '.example', Array(5).fill('a'.repeat(51)).join('.'),
  ]) {
    assert.equal((await post({ hostname })).status, 400, JSON.stringify(hostname));
  }
  assert.equal((await post(valid, headers, '/check?sms=private')).status, 400);
  assert.deepEqual(lookups, []);
});

test('GET /check rejects a hostname in the request target', async () => {
  const res = await fetch(`${base}/check?hostname=pay2.example`, { headers });
  assert.equal(res.status, 405);
  assert.equal(res.headers.get('allow'), 'POST');
});

test('POST /check enforces JSON, authentication and body size', async () => {
  const valid = { hostname: 'www.gov.il' };
  assert.equal((await post(valid, {
    ...headers, 'content-type': 'text/plain',
  })).status, 415);
  assert.equal((await post(valid, {})).status, 401);
  assert.equal((await fetch(`${base}/nope`)).status, 404);
  assert.equal((await post('x'.repeat(10_000))).status, 413);
});

test('/health answers without a token', async () => {
  const res = await fetch(`${base}/health`);
  assert.deepEqual(await res.json(), { ok: true });
});

test('logs omit accepted hostnames and rejected private data', async () => {
  logs.length = 0;
  await post({ hostname: 'www.gov.il' });
  await post({ hostname: 'www.gov.il/pay?code=123456' });
  await post({ hostname: 'www.gov.il', sms: 'private', sender: '0501234567' });
  assert.equal(logs.length, 1);
  assert.equal(JSON.parse(logs[0]).verdict, 'safe');
  assert.doesNotMatch(logs[0], /www\.gov\.il|123456|private|0501234567/);
});
