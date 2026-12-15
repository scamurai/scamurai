import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  BadUrlError,
  ReputationChecker,
  SAFE_BROWSING_TEST_URL,
  isListedHost,
  normaliseUrl,
  safeBrowsingLookup,
} from '../src/reputation.mjs';
import { TRUSTED_DOMAINS, TRUSTED_HOSTS } from '../src/trusted_domains.mjs';

const GOOD_URL = 'https://www.gov.il/he/departments/ministry_of_health';

/** A fake Safe Browsing that lists exactly [listed]. */
function fakeLookup(listed = [], { fail = false } = {}) {
  const calls = [];
  const lookup = async (url) => {
    calls.push(url);
    if (fail) throw new Error('down');
    return listed.includes(url)
      ? { listed: true, cacheSeconds: 300 }
      : { listed: false, cacheSeconds: 300 };
  };
  return { lookup, calls };
}

test('normaliseUrl accepts http(s) and bare hosts, drops the fragment', () => {
  assert.equal(normaliseUrl('example.com/a').href, 'https://example.com/a');
  assert.equal(
    normaliseUrl(' HTTP://Example.COM/a#x ').href,
    'http://example.com/a',
  );
  assert.equal(normaliseUrl('example.com:8443/a').href, 'https://example.com:8443/a');
  for (const bad of [
    '', 'javascript:alert(1)', 'ftp://x.test', 'https://', 42,
    'https://user:password@example.com/', 'https://192.168.1.1/',
    'http://localhost/', 'https://service.local/', 'https://a.test/a b',
  ]) {
    assert.throws(() => normaliseUrl(bad), BadUrlError, String(bad));
  }
  assert.throws(() => normaliseUrl(`https://a.test/${'x'.repeat(2100)}`), BadUrlError);
});

test('isListedHost matches subdomains only on a dot boundary', () => {
  assert.ok(isListedHost('www.gov.il', ['gov.il']));
  assert.ok(isListedHost('GOV.IL.', ['gov.il']));
  assert.ok(!isListedHost('evil-gov.il', ['gov.il']));
  assert.ok(!isListedHost('gov.il.evil.test', ['gov.il']));
});

test('trusted list has no shared hosting or link-shortener domains', () => {
  const shared = ['google.com', 'github.io', 'replit.app', 'bit.ly', 'wixsite.com'];
  for (const domain of shared) {
    assert.ok(!isListedHost(`someone.${domain}`, TRUSTED_DOMAINS), domain);
  }
});

test('a known phishing test URL is malicious, a known good URL is safe', async () => {
  const { lookup } = fakeLookup([SAFE_BROWSING_TEST_URL]);
  const checker = new ReputationChecker({ lookup, trustedDomains: TRUSTED_DOMAINS });
  assert.deepEqual(await checker.check(SAFE_BROWSING_TEST_URL), {
    verdict: 'malicious',
    source: 'safe-browsing',
    cacheSeconds: 300,
  });
  assert.equal((await checker.check(GOOD_URL)).verdict, 'safe');
});

test('a listed URL on a trusted domain is still malicious', async () => {
  const bad = 'https://www.gov.il/hacked-page';
  const { lookup } = fakeLookup([bad]);
  const checker = new ReputationChecker({ lookup, trustedDomains: ['gov.il'] });
  assert.equal((await checker.check(bad)).verdict, 'malicious');
});

test('an unlisted, untrusted URL is unknown, not safe', async () => {
  const { lookup } = fakeLookup();
  const checker = new ReputationChecker({ lookup, trustedDomains: ['gov.il'] });
  assert.deepEqual(await checker.check('https://brand-new-site.test/login'), {
    verdict: 'unknown',
    source: 'none',
    cacheSeconds: 300,
  });
});

test('an upstream failure returns unknown even for trusted hosts and is not cached', async () => {
  const { lookup, calls } = fakeLookup([], { fail: true });
  const checker = new ReputationChecker({ lookup, trustedDomains: ['gov.il'] });
  assert.equal((await checker.check(GOOD_URL)).verdict, 'unknown');
  const first = await checker.check('https://other.test/');
  assert.deepEqual(first, { verdict: 'unknown', source: 'lookup-failed', cacheSeconds: 0 });
  await checker.check('https://other.test/');
  assert.equal(calls.filter((u) => u === 'https://other.test/').length, 2);
});

test('without an API key only the trusted list is used', async () => {
  const checker = new ReputationChecker({ lookup: null, trustedDomains: ['gov.il'] });
  assert.equal((await checker.check(GOOD_URL)).verdict, 'safe');
  assert.equal((await checker.check(SAFE_BROWSING_TEST_URL)).verdict, 'unknown');
});

test('decisions are cached until they expire', async () => {
  let now = 0;
  const { lookup, calls } = fakeLookup([SAFE_BROWSING_TEST_URL]);
  const checker = new ReputationChecker({
    lookup,
    trustedDomains: [],
    now: () => now,
  });
  await checker.check(SAFE_BROWSING_TEST_URL);
  now = 299_000;
  await checker.check(SAFE_BROWSING_TEST_URL);
  assert.equal(calls.length, 1);
  now = 301_000;
  await checker.check(SAFE_BROWSING_TEST_URL);
  assert.equal(calls.length, 2);
});

test('the cache drops its oldest entry when full', async () => {
  const { lookup, calls } = fakeLookup();
  const checker = new ReputationChecker({ lookup, trustedDomains: [], maxEntries: 2 });
  for (const host of ['a', 'b', 'c']) await checker.check(`https://${host}.test/`);
  await checker.check('https://a.test/');
  assert.equal(calls.length, 4);
});

test('safeBrowsingLookup sends only the URL and reads matches', async () => {
  const requests = [];
  const fetchImpl = async (endpoint, init) => {
    requests.push({ endpoint, body: JSON.parse(init.body) });
    const url = JSON.parse(init.body).threatInfo.threatEntries[0].url;
    const matches =
      url === SAFE_BROWSING_TEST_URL
        ? [{ threatType: 'SOCIAL_ENGINEERING', cacheDuration: '300s' }]
        : undefined;
    return { ok: true, json: async () => (matches ? { matches } : {}) };
  };
  const lookup = safeBrowsingLookup('KEY 1', { fetchImpl });
  assert.deepEqual(await lookup(SAFE_BROWSING_TEST_URL), {
    listed: true,
    cacheSeconds: 300,
  });
  assert.deepEqual(await lookup(GOOD_URL), { listed: false, cacheSeconds: 300 });
  assert.ok(requests[0].endpoint.endsWith('?key=KEY%201'));
  assert.deepEqual(requests[0].body.threatInfo.threatEntries, [
    { url: SAFE_BROWSING_TEST_URL },
  ]);
});

test('safeBrowsingLookup rejects on an HTTP error and on timeout', async () => {
  const failing = safeBrowsingLookup('k', {
    fetchImpl: async () => ({ ok: false, status: 403 }),
  });
  await assert.rejects(failing('https://a.test/'), /HTTP 403/);

  const slow = safeBrowsingLookup('k', {
    timeoutMs: 50,
    fetchImpl: (_, init) =>
      new Promise((_, reject) =>
        init.signal.addEventListener('abort', () => reject(init.signal.reason)),
      ),
  });
  // AbortSignal.timeout does not keep Node running; the server's socket does.
  const keepAlive = setTimeout(() => {}, 1000);
  await assert.rejects(slow('https://a.test/'));
  clearTimeout(keepAlive);
});

test('bundled blocks win without sending a request to the provider', async () => {
  const { lookup, calls } = fakeLookup();
  const checker = new ReputationChecker({
    lookup, trustedDomains: ['example.test'], blockedDomains: ['bad.example.test'],
  });
  assert.equal((await checker.check('https://bad.example.test/a')).source, 'blocklist');
  assert.equal((await checker.check('https://bad.example.test/a')).verdict, 'malicious');
  assert.equal(calls.length, 0);
});

test('only HTTPS on the standard port can qualify for a trusted-host verdict', async () => {
  const checker = new ReputationChecker({ trustedDomains: ['gov.il'] });
  for (const url of ['http://www.gov.il', 'https://www.gov.il:8443']) {
    assert.equal((await checker.check(url)).verdict, 'unknown');
  }
});

test('malformed provider responses cannot make a trusted URL safe', async () => {
  const lookup = safeBrowsingLookup('key', {
    fetchImpl: async () => ({ ok: true, json: async () => ({ matches: 'bad' }) }),
  });
  const checker = new ReputationChecker({ lookup, trustedDomains: ['gov.il'] });
  assert.equal((await checker.check(GOOD_URL)).verdict, 'unknown');
});

test('verified retail and bank hosts do not confer trust on sibling or delegated hosts', async () => {
  const checker = new ReputationChecker({
    trustedDomains: TRUSTED_DOMAINS,
    trustedHosts: TRUSTED_HOSTS,
  });
  for (const url of [
    'https://ksp.co.il/',
    'https://dsdoc.ksp.co.il/notification/example',
    'https://www.mercantile.co.il/',
  ]) {
    assert.equal((await checker.check(url)).verdict, 'safe', url);
  }
  for (const url of [
    'https://campaign.ksp.co.il/',
    'https://sub.dsdoc.ksp.co.il/',
    'https://ksp.co.il.evil.test/',
    'https://links.private.mercantile.co.il/',
    'https://mcdonaldsisrael.onelink.me/',
    'https://postil.co.il/',
    'http://ksp.co.il/',
  ]) {
    assert.equal((await checker.check(url)).verdict, 'unknown', url);
  }
});

test('a blocklist match or provider failure overrides verified HTTPS hosts', async () => {
  const { lookup } = fakeLookup([], { fail: true });
  const checker = new ReputationChecker({
    lookup, trustedDomains: [], trustedHosts: TRUSTED_HOSTS,
    blockedDomains: ['ksp.co.il'],
  });
  assert.equal((await checker.check('https://ksp.co.il/')).verdict, 'malicious');
  assert.equal((await checker.check('https://www.mercantile.co.il/')).verdict, 'unknown');
});

test('provider match caching never extends the reported lifetime', async () => {
  for (const [duration, expected] of [
    ['1.999s', 1], ['0.999s', 0], ['0s', 0], [undefined, 0], ['300oops', 0],
  ]) {
    const lookup = safeBrowsingLookup('test-key', {
      fetchImpl: async () => ({
        ok: true, json: async () => ({ matches: [{ cacheDuration: duration }] }),
      }),
    });
    assert.deepEqual(await lookup(GOOD_URL), { listed: true, cacheSeconds: expected });
  }
});
