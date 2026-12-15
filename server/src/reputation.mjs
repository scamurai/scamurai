// Link-reputation check (T-2.4.1, issue #78). Plain Node, no dependencies,
// so it runs on any host (see the HLD feedback on vendor lock-in).
//
// A URL is:
//   malicious  when Google Safe Browsing lists it;
//   safe       when its host is an official domain from trusted_domains.mjs
//              and Safe Browsing does not list it;
//   unknown    otherwise, including when Safe Browsing does not answer.
// "Not listed" alone is never "safe": a new phishing site is not listed yet.

/** Safe Browsing's own test page; it is always listed as phishing. */
export const SAFE_BROWSING_TEST_URL =
  'http://testsafebrowsing.appspot.com/s/phishing.html';

const MAX_URL_LENGTH = 2048;

/** Thrown for input that is not an http(s) URL. */
export class BadUrlError extends Error {}

/**
 * Parses [input] as an http(s) URL. A bare host such as `example.com/a`
 * gets `https://`. The fragment is dropped: it never reaches the server.
 */
export function normaliseUrl(input) {
  if (typeof input !== 'string') throw new BadUrlError('url must be a string');
  const text = input.trim();
  if (text === '' || text.length > MAX_URL_LENGTH) {
    throw new BadUrlError('url is empty or too long');
  }
  if (/[\s\\\x00-\x1f\x7f]/u.test(text) || text.startsWith('/')) {
    throw new BadUrlError('url contains invalid characters');
  }
  const hasScheme = /^[a-z][a-z0-9+.-]*:/i.test(text) &&
    !/^[^/:?#]+:\d+(?:[/?#]|$)/.test(text);
  let url;
  try {
    url = new URL(hasScheme ? text : `https://${text}`);
  } catch {
    throw new BadUrlError('url is not valid');
  }
  if (url.protocol !== 'http:' && url.protocol !== 'https:') {
    throw new BadUrlError('only http and https links are checked');
  }
  const host = normaliseHost(url.hostname);
  if (url.username || url.password || !host.includes('.') ||
      !host.split('.').every((label) => /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/i.test(label)) ||
      /^(?:\d{1,3}\.){3}\d{1,3}$/.test(host) ||
      /\.(localhost|local|internal|lan|home|onion)$/.test(host)) {
    throw new BadUrlError('use a public hostname without credentials');
  }
  url.hostname = host;
  url.hash = '';
  return url;
}

function normaliseHost(host) {
  return host.trim().toLowerCase().replace(/\.$/, '');
}

/**
 * Whether [host] is a listed domain or a subdomain of one. Same rule as
 * `isBlockedHost` in lib/filter/link_finder.dart: `evil-gov.il` and
 * `gov.il.evil.test` do not match `gov.il`.
 */
export function isListedHost(host, domains) {
  const h = normaliseHost(host);
  return domains.some((entry) => {
    const d = normaliseHost(entry);
    return d !== '' && (h === d || h.endsWith(`.${d}`));
  });
}

/**
 * A lookup against the Safe Browsing v4 Lookup API. Resolves to
 * `{ listed, cacheSeconds }`; rejects on a network error, an HTTP error or
 * after [timeoutMs].
 */
export function safeBrowsingLookup(
  apiKey,
  { fetchImpl = fetch, timeoutMs = 600 } = {},
) {
  const endpoint =
    'https://safebrowsing.googleapis.com/v4/threatMatches:find?key=' +
    encodeURIComponent(apiKey);
  return async (url) => {
    const response = await fetchImpl(endpoint, {
      method: 'POST',
      redirect: 'error',
      headers: { 'content-type': 'application/json' },
      signal: AbortSignal.timeout(timeoutMs),
      body: JSON.stringify({
        client: { clientId: 'scamurai', clientVersion: '1.0.0' },
        threatInfo: {
          threatTypes: [
            'MALWARE',
            'SOCIAL_ENGINEERING',
            'UNWANTED_SOFTWARE',
            'POTENTIALLY_HARMFUL_APPLICATION',
          ],
          platformTypes: ['ANY_PLATFORM'],
          threatEntryTypes: ['URL'],
          threatEntries: [{ url }],
        },
      }),
    });
    if (!response.ok) {
      throw new Error(`Safe Browsing answered HTTP ${response.status}`);
    }
    const body = await response.json();
    if (body === null || typeof body !== 'object' || Array.isArray(body) ||
        (Object.keys(body).length > 0 && !Array.isArray(body.matches))) {
      throw new Error('Invalid Safe Browsing response');
    }
    const matches = body.matches ?? [];
    if (matches.length === 0) return { listed: false, cacheSeconds: 300 };
    const seconds = Math.min(...matches.map(({ cacheDuration }) => {
      if (typeof cacheDuration !== 'string' || !/^\d+(?:\.\d{1,9})?s$/.test(cacheDuration)) {
        return 0;
      }
      const duration = Number(cacheDuration.slice(0, -1));
      return Number.isSafeInteger(Math.floor(duration)) ? Math.floor(duration) : 0;
    }));
    return { listed: true, cacheSeconds: seconds };
  };
}

/**
 * Decides URLs and caches the decisions, so a link sent to many seniors is
 * looked up once. [lookup] may be null (no API key): only the trusted list
 * and the bundled blocklist are used then.
 */
export class ReputationChecker {
  constructor({
    lookup,
    trustedDomains,
    blockedDomains = [],
    trustedHosts = [],
    now = () => Date.now(),
    maxEntries = 10000,
  }) {
    this.lookup = lookup;
    this.trustedDomains = trustedDomains;
    this.blockedDomains = blockedDomains;
    this.trustedHosts = new Set(trustedHosts.map(normaliseHost));
    this.now = now;
    this.maxEntries = maxEntries;
    this.cache = new Map();
  }

  /** Resolves to `{ verdict, source, cacheSeconds }`; throws BadUrlError. */
  async check(input) {
    const url = normaliseUrl(input);
    if (isListedHost(url.hostname, this.blockedDomains)) {
      return { verdict: 'malicious', source: 'blocklist', cacheSeconds: 300 };
    }
    const key = url.href;
    const cached = this.cache.get(key);
    if (cached && cached.expires > this.now()) return cached.decision;
    this.cache.delete(key);

    let decision = null;
    let lookupFailed = false;
    if (this.lookup) {
      try {
        const result = await this.lookup(key);
        if (result.listed) {
          decision = {
            verdict: 'malicious',
            source: 'safe-browsing',
            cacheSeconds: result.cacheSeconds,
          };
        }
      } catch {
        lookupFailed = true;
      }
    }
    if (!decision && !lookupFailed && url.protocol === 'https:' && !url.port &&
        (this.trustedHosts.has(url.hostname) || isListedHost(url.hostname, this.trustedDomains))) {
      decision = { verdict: 'safe', source: 'trusted-list', cacheSeconds: 300 };
    }
    if (!decision) {
      // Do not cache an answer we only gave because Safe Browsing failed.
      decision = {
        verdict: 'unknown',
        source: lookupFailed ? 'lookup-failed' : 'none',
        cacheSeconds: lookupFailed ? 0 : 300,
      };
    }
    if (decision.cacheSeconds > 0) this.remember(key, decision);
    return decision;
  }

  remember(key, decision) {
    if (this.cache.size >= this.maxEntries) {
      // Maps keep insertion order: drop the oldest entry.
      this.cache.delete(this.cache.keys().next().value);
    }
    this.cache.set(key, {
      decision,
      expires: this.now() + decision.cacheSeconds * 1000,
    });
  }
}
