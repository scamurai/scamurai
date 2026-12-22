import assert from 'node:assert/strict';
import { test } from 'node:test';
import { rdapLookup, safeBrowsingLookup } from '../src/providers.mjs';

const signal = new AbortController().signal;

test('Safe Browsing checks only both hostname roots and honors the cache duration', async () => {
  const lookup = safeBrowsingLookup('test-key', {
    fetchImpl: async (url, init) => {
      const endpoint = new URL(url);
      assert.equal(endpoint.origin + endpoint.pathname,
        'https://safebrowsing.googleapis.com/v5/urls:search');
      assert.deepEqual([...endpoint.searchParams], [
        ['urls', 'https://pay.bank.example/'],
        ['urls', 'http://pay.bank.example/'],
      ]);
      assert.equal(new Headers(init.headers).get('x-goog-api-key'), 'test-key');
      assert.equal(init.body, undefined);
      assert.equal(init.signal, signal);
      assert.equal(init.redirect, 'error');
      return Response.json({
        threats: [{ url: 'https://pay.bank.example/', threatTypes: ['SOCIAL_ENGINEERING'] }],
        cacheDuration: '1.250s',
      });
    },
  });
  assert.deepEqual(await lookup('pay.bank.example', signal), { listed: true, cacheSeconds: 1.25 });
});

test('Safe Browsing distinguishes a clean response from malformed or failed lookups', async () => {
  const check = (response) =>
    safeBrowsingLookup('key', { fetchImpl: async () => response })('bank.example', signal);
  assert.deepEqual(await check(Response.json({ cacheDuration: '0s' })), {
    listed: false, cacheSeconds: 0,
  });
  for (const body of [
    {}, { cacheDuration: '-1s' }, { cacheDuration: '60' }, { cacheDuration: '60s', threats: {} },
    { cacheDuration: '60s', threats: [null] }, { cacheDuration: '60s', threats: [{}] },
  ]) {
    await assert.rejects(check(Response.json(body)));
  }
  await assert.rejects(check(new Response(null, { status: 503 })), /503/);
});

const bootstrap = 'https://data.iana.org/rdap/dns.json';
const services = [
  [['example'], ['http://insecure.test/', 'https://registry.test/rdap']],
  [['test'], ['http://insecure.test/']],
];
const now = () => Date.UTC(2026, 11, 22);
const event = (eventAction, eventDate) => ({ eventAction, eventDate });

test('RDAP uses the HTTPS IANA service, skips missing .il and never follows redirects', async () => {
  const requests = [];
  const lookup = rdapLookup({
    now,
    fetchImpl: async (url, init) => {
      assert.equal(init.signal, signal);
      assert.equal(init.redirect, 'error');
      requests.push(String(url));
      if (String(url) === bootstrap) return Response.json({ services });
      assert.equal(new Headers(init.headers).get('accept'), 'application/rdap+json');
      return Response.json({
        ldhName: 'BANK.EXAMPLE',
        events: [
          event('reregistration', '2026-12-10T12:00:00Z'),
          event('last changed', '2026-12-20T00:00:00Z'),
          event('registration', '2018-01-01T00:00:00Z'),
        ],
      });
    },
  });
  assert.equal(await lookup('bank.co.il', signal), null);
  assert.equal(await lookup('bank.test', signal), null);
  assert.equal(await lookup('bank.example', signal), Date.UTC(2026, 11, 10, 12));
  assert.deepEqual(requests, [bootstrap, 'https://registry.test/rdap/domain/bank.example']);
});

test('RDAP distinguishes unavailable dates from invalid dates and mismatched domains', async () => {
  const check = (response) => rdapLookup({
    now,
    fetchImpl: async (url) => String(url) === bootstrap ? Response.json({ services }) : response,
  })('bank.example', signal);
  const registration = (date) => event('registration', date);
  const ldhName = 'bank.example';
  assert.equal(await check(new Response(null, { status: 404 })), null);
  assert.equal(await check(Response.json({
    ldhName,
    events: [event('renewal', '2026-12-20T00:00:00Z')],
    entities: [{ events: [registration('2026-12-21T00:00:00Z')] }],
  })), null);
  await assert.rejects(check(Response.json({ ldhName: 'other.example' })), /domain/i);
  for (const date of ['invalid', 0, '2099-12-31T00:00:00Z']) {
    await assert.rejects(check(Response.json({ ldhName, events: [registration(date)] })), /date/i);
  }
  await assert.rejects(check(new Response(null, { status: 503 })), /503/);
});
