import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { createApp } from '../src/app.mjs';
import { ReputationChecker, SAFE_BROWSING_TEST_URL } from '../src/reputation.mjs';

let server;
let base;
const logs = [];

before(async () => {
  const checker = new ReputationChecker({
    lookup: async (url) => ({ listed: url === SAFE_BROWSING_TEST_URL, cacheSeconds: 300 }),
    trustedDomains: ['gov.il'],
  });
  server = createApp({ checker, clientToken: 'secret', log: (l) => logs.push(l) });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

after(() => server.close());

const headers = { 'x-client-token': 'secret', 'content-type': 'application/json' };

async function post(body, extra = headers) {
  const res = await fetch(`${base}/check`, {
    method: 'POST',
    headers: extra,
    body: typeof body === 'string' ? body : JSON.stringify(body),
  });
  return { status: res.status, body: await res.json() };
}

test('POST /check returns the verdict', async () => {
  assert.deepEqual(await post({ url: SAFE_BROWSING_TEST_URL }), {
    status: 200,
    body: { verdict: 'malicious', source: 'safe-browsing', cacheSeconds: 300 },
  });
  assert.equal((await post({ url: 'https://www.gov.il/' })).body.verdict, 'safe');
  assert.equal((await post({ url: 'https://new.test/' })).body.verdict, 'unknown');
});

test('GET /check rejects a URL in the request target', async () => {
  const res = await fetch(
    `${base}/check?url=${encodeURIComponent(SAFE_BROWSING_TEST_URL)}`,
    { headers },
  );
  assert.equal(res.status, 405);
  assert.equal(res.headers.get('allow'), 'POST');
});

test('bad requests get 400, a missing token 401, other paths 404', async () => {
  assert.equal((await post({ url: 'javascript:alert(1)' })).status, 400);
  assert.equal((await post({})).status, 400);
  assert.equal((await post('not json')).status, 400);
  assert.equal((await post('null')).status, 400);
  assert.equal((await post({ url: 'https://www.gov.il/', sms: 'private' })).status, 400);
  assert.equal((await post({ url: 'https://www.gov.il/' }, {
    ...headers, 'content-type': 'text/plain',
  })).status, 415);
  assert.equal((await post({ url: 'https://www.gov.il/' }, {})).status, 401);
  assert.equal((await fetch(`${base}/nope`)).status, 404);
  assert.equal((await post('x'.repeat(10_000))).status, 413);
});

test('/health answers without a token', async () => {
  const res = await fetch(`${base}/health`);
  assert.deepEqual(await res.json(), { ok: true });
});

test('the log contains neither the host nor the URL', async () => {
  logs.length = 0;
  await post({ url: 'https://www.gov.il/pay?code=123456' });
  assert.equal(logs.length, 1);
  assert.equal(JSON.parse(logs[0]).verdict, 'safe');
  assert.ok(!logs[0].includes('www.gov.il'));
  assert.ok(!logs[0].includes('123456'));
});
