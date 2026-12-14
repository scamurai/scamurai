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
import { TRUSTED_DOMAINS } from '../src/trusted_domains.mjs';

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
  for (const bad of ['', 'javascript:alert(1)', 'ftp://x.test', 'https://', 42]) {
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

test('when Safe Browsing fails: trusted is safe, the rest unknown and not cached', async () => {
  const { lookup, calls } = fakeLookup([], { fail: true });
  const checker = new ReputationChecker({ lookup, trustedDomains: ['gov.il'] });
  assert.equal((await checker.check(GOOD_URL)).verdict, 'safe');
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
