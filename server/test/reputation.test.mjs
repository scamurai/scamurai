import assert from 'node:assert/strict';
import { test } from 'node:test';
import { rdapLookup } from '../src/providers.mjs';
import { BadUrlError, ReputationChecker, isListedHost, normaliseHostname } from '../src/reputation.mjs';
import { TRUSTED_DOMAINS, TRUSTED_HOSTS } from '../src/trusted_domains.mjs';

const NOW = Date.UTC(2026, 11, 22);
const DAY = 86_400_000;

function fixture(options = {}) {
  const calls = [];
  const checker = new ReputationChecker({
    now: () => NOW,
    trustedDomains: TRUSTED_DOMAINS,
    trustedHosts: TRUSTED_HOSTS,
    blockedDomains: ['blocked.example'],
    lookup: async (host) => {
      calls.push('threat ' + host);
      return { listed: host === 'unsafe.gov.il', cacheSeconds: 300 };
    },
    registration: async (domain) => {
      calls.push('age ' + domain);
      return NOW - 31 * DAY;
    },
    ...options,
  });
  return { checker, calls };
}

test('only full ASCII hostnames are accepted, with case and final dot normalized', () => {
  assert.equal(normaliseHostname('Pay2.Bank.Example.'), 'pay2.bank.example');
  for (const value of [
    'xn--example.com..', ' x.test', 'x.test ', 'x.test\n', 'x.test:443',
    'x.test/?code=abc', 'https://x.test', 'user@x.test', 'x.internal',
    'localhost', '1.2.3.4', '1.2.3.4.', '0x7f.0.0.1', '12345', 'abc.1', null,
  ]) assert.throws(() => normaliseHostname(value), BadUrlError, String(value));
});

test('domain matches require a label boundary and shared hosts are never trusted', () => {
  assert.ok(isListedHost('WWW.GOV.IL.', ['gov.il']));
  for (const name of ['evil-gov.il', 'gov.il.evil.test', 'google.com', 'sites.google.com',
    'forms.gle', 'docs.google.com', 'github.io', 'replit.app', 'bit.ly', 'wixsite.com']) {
    assert.ok(!isListedHost(name, TRUSTED_DOMAINS), name);
    assert.ok(!TRUSTED_HOSTS.includes(name));
  }
});

test('a local block takes priority over trust and avoids both providers', async () => {
  const { checker, calls } = fixture({ trustedDomains: ['blocked.example'] });
  const result = await checker.check('pay.blocked.example');
  assert.equal(result.verdict, 'malicious');
  assert.equal(result.source, 'blocklist');
  assert.deepEqual(calls, []);
});

test('Safe Browsing overrides a trusted host and skips registration', async () => {
  const { checker, calls } = fixture();
  const result = await checker.check('unsafe.gov.il');
  assert.equal(result.verdict, 'malicious');
  assert.equal(result.source, 'safe-browsing');
  assert.deepEqual(calls, ['threat unsafe.gov.il']);
});

test('exact trusted hosts do not confer trust on siblings, subdomains or redirects', async () => {
  const { checker } = fixture();
  for (const host of ['www.gov.il', 'ksp.co.il', 'dsdoc.ksp.co.il', 'www.mercantile.co.il']) {
    assert.equal((await checker.check(host)).verdict, 'safe', host);
  }
  for (const host of ['campaign.ksp.co.il', 'sub.dsdoc.ksp.co.il', 'ksp.co.il.evil.test',
    'links.private.mercantile.co.il', 'postil.co.il', 'unrated.example']) {
    assert.equal((await checker.check(host)).verdict, 'unknown', host);
  }
});

test('domain age uses the registrable domain and cannot grant trust by itself', async () => {
  const { checker, calls } = fixture();
  assert.equal((await checker.check('a.shop.example.co.il')).verdict, 'unknown');
  assert.equal((await checker.check('b.shop.example.co.il')).verdict, 'unknown');
  assert.deepEqual(calls, [
    'threat a.shop.example.co.il', 'age example.co.il', 'threat b.shop.example.co.il',
  ]);
});

test('a domain younger than 30 days overrides trust until the exact boundary', async () => {
  let now = NOW;
  const { checker, calls } = fixture({
    now: () => now,
    registration: async () => NOW - 30 * DAY + 1000,
  });
  const first = await checker.check('dsdoc.ksp.co.il');
  assert.equal(first.verdict, 'suspicious');
  assert.equal(first.source, 'domain-age');
  assert.equal(first.cacheSeconds, 1);
  now += 1000;
  assert.equal((await checker.check('dsdoc.ksp.co.il')).verdict, 'safe');
  assert.deepEqual(calls, ['threat dsdoc.ksp.co.il']);
});

test('absent registration dates are explicit and cannot upgrade unknown websites', async () => {
  const { checker } = fixture({ registration: async () => null });
  const decision = await checker.check('merchant.co.il');
  assert.equal(decision.verdict, 'unknown');
  assert.equal(decision.reason, 'registration-unavailable');
});

test('limits cache size, expiry is independent for threat and age answers', async () => {
  let now = NOW;
  const { checker, calls } = fixture({ now: () => now });
  await checker.check('A.Example.');
  now += 299_000;
  assert.equal((await checker.check('a.example')).cacheSeconds, 1);
  now += 1000;
  await checker.check('a.example');
  assert.deepEqual(calls, ['threat a.example', 'age a.example', 'threat a.example']);
  now += DAY;
  await checker.check('a.example');
  assert.deepEqual(calls.slice(-2), ['threat a.example', 'age a.example']);

  const small = fixture({ maxEntries: 2, registration: null });
  for (const name of ['a', 'b', 'c', 'a']) await small.checker.check(name + '.example');
  assert.equal(small.calls.length, 4);
});

test('positive matches expire at the provider deadline, including subsecond TTLs', async () => {
  let now = NOW;
  let calls = 0;
  const { checker } = fixture({
    now: () => now,
    lookup: async () => ({ listed: ++calls === 1, cacheSeconds: 0.5 }),
  });
  assert.equal((await checker.check('ksp.co.il')).verdict, 'malicious');
  now += 499;
  assert.equal((await checker.check('ksp.co.il')).verdict, 'malicious');
  now += 1;
  assert.equal((await checker.check('ksp.co.il')).verdict, 'safe');
  assert.equal(calls, 2);
});

test('a failed IANA bootstrap preserves trust without Safe Browsing and never grants it', async () => {
  let attempts = 0;
  const { checker } = fixture({
    lookup: null,
    registration: rdapLookup({ fetchImpl: async () => {
      attempts++;
      throw new Error('IANA offline');
    } }),
  });
  assert.deepEqual(await checker.check('www.gov.il'), {
    verdict: 'safe', source: 'trusted-list', reason: 'trusted-host', cacheSeconds: 0,
  });
  assert.equal((await checker.check('www.gov.il')).verdict, 'safe');
  assert.equal((await checker.check('unlisted.co.il')).verdict, 'unknown');
  assert.equal(attempts, 3);
});

test('a registry failure after a clear threat result is retried and a young domain still wins', async () => {
  let attempts = 0;
  const { checker, calls } = fixture({
    registration: async () => {
      if (++attempts === 1) throw new Error('registry offline');
      return NOW - DAY;
    },
  });
  assert.equal((await checker.check('ksp.co.il')).verdict, 'safe');
  assert.equal((await checker.check('ksp.co.il')).verdict, 'suspicious');
  assert.deepEqual(calls, ['threat ksp.co.il']);
});

test('failed threat checks and failed age checks on untrusted hosts stay unknown and retry', async () => {
  for (const [provider, host] of [['lookup', 'ksp.co.il'], ['registration', 'unlisted.co.il']]) {
    let failures = 0;
    const { checker } = fixture({ [provider]: async () => {
      failures++;
      throw new Error('offline');
    } });
    for (let i = 0; i < 2; i++) {
      const result = await checker.check(host);
      assert.equal(result.verdict, 'unknown');
      assert.equal(result.reason, 'provider-unavailable');
      assert.equal(result.cacheSeconds, 0);
    }
    assert.equal(failures, 2);
  }
});

test('a Safe Browsing timeout stays unknown even on a trusted host', async () => {
  const { checker, calls } = fixture({ timeoutMs: 20, lookup: () => new Promise(() => {}) });
  const decision = await checker.check('www.gov.il');
  assert.equal(decision.verdict, 'unknown');
  assert.equal(decision.reason, 'provider-timeout');
  assert.deepEqual(calls, []);
});

test('a registry timeout cannot grant trust to an unlisted host', async () => {
  const { checker } = fixture({ timeoutMs: 20, registration: () => new Promise(() => {}) });
  const decision = await checker.check('unlisted.co.il');
  assert.equal(decision.verdict, 'unknown');
  assert.equal(decision.reason, 'provider-timeout');
});

test('a slow registry preserves trust at the shared deadline even if it ignores cancellation', async () => {
  let firstSignal;
  const { checker } = fixture({
    timeoutMs: 80,
    lookup: async (_, signal) => {
      firstSignal = signal;
      await new Promise((resolve) => setTimeout(resolve, 20));
      return { listed: false, cacheSeconds: 10 };
    },
    registration: (_, signal) => {
      assert.equal(signal, firstSignal);
      return new Promise(() => {});
    },
  });
  const start = performance.now();
  const decision = await checker.check('ksp.co.il');
  assert.deepEqual(decision, {
    verdict: 'safe', source: 'trusted-list', reason: 'trusted-host', cacheSeconds: 0,
  });
  assert.equal(firstSignal.aborted, true);
  assert.ok(performance.now() - start < 650);
});

test('with providers disabled only the bundled lists are authoritative', async () => {
  const { checker } = fixture({ lookup: null, registration: null });
  assert.equal((await checker.check('www.gov.il')).verdict, 'safe');
  assert.equal((await checker.check('new.example')).verdict, 'unknown');
  assert.equal((await checker.check('blocked.example')).verdict, 'malicious');
});
