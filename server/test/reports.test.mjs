import assert from 'node:assert/strict';
import { once } from 'node:events';
import { test } from 'node:test';
import { configuredApp } from '../src/config.mjs';
import { recordReport } from '../src/reports.mjs';

const report = { hostname: 'Pay2.Bank.Example.' };
const ip = '192.0.2.1';

test('each host keeps just a count and the first and last report times', () => {
  const rows = new Map();
  const kv = { get: (key) => rows.get(key), put: (key, value) => rows.set(key, value) };
  recordReport(kv, 'bank.example', 100);
  recordReport(kv, 'pay.bank.example', 200);
  recordReport(kv, 'bank.example', 300);
  recordReport(kv, 'bank.example', 400);
  assert.deepEqual([...rows], [
    ['bank.example', { count: 3, firstReportedAt: 100, lastReportedAt: 400 }],
    ['pay.bank.example', { count: 1, firstReportedAt: 200, lastReportedAt: 200 }],
  ]);
});

async function setup(t, { allowed = true, failWrite = false, noLimiter = false } = {}) {
  const keys = [];
  const writes = [];
  const store = {
    async record(...args) {
      if (failWrite) throw new Error(`Could not store ${args[0]}`);
      writes.push(args);
      return { count: 12 };
    },
  };
  const server = configuredApp({
    CLIENT_TOKEN: 'secret',
    REPORTS: { getByName: () => store },
    REPORT_RATE_LIMIT: noLimiter ? undefined : {
      async limit({ key }) {
        keys.push(key);
        return { success: allowed };
      },
    },
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.close());
  const base = `http://127.0.0.1:${server.address().port}`;

  async function post(body, path = '/report', headers = {}) {
    const res = await fetch(base + path, {
      method: 'POST',
      headers: {
        'content-type': 'application/json', 'x-client-token': 'secret',
        'cf-connecting-ip': ip, ...headers,
      },
      body: typeof body === 'string' ? body : JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  }
  return { base, post, writes, keys };
}

test('POST /report stores only the normalized full hostname and returns no counts', async (t) => {
  const { post, writes } = await setup(t);
  assert.deepEqual(await post(report), { status: 200, body: { ok: true } });
  assert.deepEqual(writes, [['pay2.bank.example']]);
});

test('reports reject text, numbers, URLs, malformed hosts and extra fields without writing', async (t) => {
  const { post, writes } = await setup(t);
  for (const hostname of [
    null, 123456, ['bank.example'], '', '0501234567', '+972501234567',
    'pay now at bank.example', 'https://bank.example', 'user@bank.example',
    'bank.example:443', 'bank.example/', 'bank.example/pay', 'bank.example?token=1',
    'bank.example#code', 'bank.example\n', '127.0.0.1', '[::1]', 'localhost',
    'host.local', 'bank..example', '-bank.example', 'bank.123', 'bank.x',
    'a'.repeat(64) + '.example', Array(5).fill('a'.repeat(51)).join('.'),
  ]) {
    assert.equal((await post({ hostname })).status, 400, JSON.stringify(hostname));
  }
  for (const body of [
    'not json', null, {}, [report], { url: 'bank.example' },
    { ...report, sms: 'private' }, { ...report, sender: '0501234567' },
    '{"hostname":"private text","hostname":"bank.example"}',
  ]) {
    assert.equal((await post(body)).status, 400, JSON.stringify(body));
  }
  assert.deepEqual(writes, []);
});

test('reports require an authenticated JSON POST with no query string', async (t) => {
  const { base, post, writes } = await setup(t);
  assert.equal((await fetch(base + '/report')).status, 405);
  assert.equal((await post(report, '/report?text=private')).status, 400);
  assert.equal((await post(report, '/report', { 'x-client-token': 'wrong' })).status, 401);
  assert.equal((await post(report, '/report', { 'content-type': 'text/plain' })).status, 415);
  assert.equal((await post('x'.repeat(8193))).status, 413);
  assert.deepEqual(writes, []);
});

test('the per-IP report limit prevents writes without throttling /check', async (t) => {
  const { post, keys, writes } = await setup(t, { allowed: false });
  assert.equal((await post(report)).status, 429);
  assert.equal((await post({ url: 'https://bank.example' }, '/check')).status, 200);
  assert.deepEqual(keys, [ip]);
  assert.deepEqual(writes, []);
});

test('a missing rate limiter disables reports', async (t) => {
  const { post, writes } = await setup(t, { noLimiter: true });
  assert.equal((await post(report)).status, 503);
  assert.deepEqual(writes, []);
});

test('storage errors neither acknowledge the report nor expose the hostname', async (t) => {
  const { post } = await setup(t, { failWrite: true });
  assert.deepEqual(await post(report), { status: 500, body: { error: 'internal error' } });
});
