import { getDomain } from 'tldts';

const DAY = 86_400_000;
const HOSTNAME = /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/i;
const LOCAL_SUFFIX = /\.(localhost|local|internal|lan|home|onion)$/i;

export class BadUrlError extends Error {}

// Validate the raw value. Parsing it as a URL would silently accept extra data.
export function normaliseHostname(input) {
  if (typeof input !== 'string') throw new BadUrlError();
  const host = input.replace(/\.$/, '');
  if (host.length > 253 || !HOSTNAME.test(host) || LOCAL_SUFFIX.test(host)) {
    throw new BadUrlError();
  }
  return host.toLowerCase();
}

export function isListedHost(host, domains) {
  const name = host.toLowerCase().replace(/\.$/, '');
  return domains.some((domain) => {
    const suffix = domain.trim().toLowerCase().replace(/\.$/, '');
    return suffix !== '' && (name === suffix || name.endsWith('.' + suffix));
  });
}

function verdict(verdict, source, reason, cacheSeconds = 0) {
  return { verdict, source, reason, cacheSeconds };
}

// The phone has 650 ms including transport. Providers share one shorter
// deadline and cache independently: host threats and domain age have different
// scopes and lifetimes. A failed request is never a negative cache entry.
export class ReputationChecker {
  constructor({
    lookup, registration, trustedDomains = [], blockedDomains = [], trustedHosts = [],
    now = Date.now, timeoutMs = 450, maxEntries = 10000,
  } = {}) {
    this.lookup = lookup;
    this.registration = registration;
    this.trustedDomains = trustedDomains;
    this.blockedDomains = blockedDomains;
    this.trustedHosts = new Set(trustedHosts.map(normaliseHostname));
    this.now = now;
    this.timeoutMs = timeoutMs;
    this.maxEntries = maxEntries;
    this.cache = new Map();
  }

  async check(input) {
    const host = normaliseHostname(input);
    if (isListedHost(host, this.blockedDomains)) {
      return verdict('malicious', 'blocklist', 'blocked-host', 300);
    }
    const trusted = this.trustedHosts.has(host) || isListedHost(host, this.trustedDomains);
    const controller = new AbortController();
    let timer;
    const deadline = new Promise((_, reject) => {
      timer = setTimeout(() => {
        reject(new Error('Provider timeout'));
        controller.abort();
      }, this.timeoutMs);
    });
    try {
      return await this.checkProviders(host, trusted, controller.signal, deadline);
    } catch {
      return verdict('unknown', 'lookup-failed',
        controller.signal.aborted ? 'provider-timeout' : 'provider-unavailable');
    } finally {
      clearTimeout(timer);
    }
  }

  async checkProviders(host, trusted, signal, deadline) {
    let expires = this.now() + 300_000;
    if (this.lookup) {
      const threat = await this.cached('threat:' + host, deadline, () => this.lookup(host, signal));
      if (threat.listed) {
        return verdict('malicious', 'safe-browsing', 'listed-host', this.secondsLeft(threat.expires));
      }
      expires = Math.min(expires, threat.expires);
    }

    const domain = getDomain(host);
    if (this.registration && domain) {
      let age;
      try {
        age = await this.cached('registration:' + domain, deadline, async () => {
          const registered = await this.registration(domain, signal);
          if (registered !== null && (!Number.isFinite(registered) || registered > this.now())) {
            throw new Error('Invalid registration date');
          }
          return { registered, cacheSeconds: registered === null ? 300 : 86400 };
        });
      } catch (error) {
        // Only a missing age can fall back to the list. Retry on the next check.
        if (!trusted) throw error;
        return verdict('safe', 'trusted-list', 'trusted-host');
      }
      expires = Math.min(expires, age.expires);
      if (age.registered !== null) {
        const threshold = age.registered + 30 * DAY;
        if (this.now() < threshold) {
          return verdict('suspicious', 'domain-age', 'registered-under-30-days',
            this.secondsLeft(Math.min(expires, threshold)));
        }
      } else if (!trusted) {
        return verdict('unknown', 'domain-age', 'registration-unavailable', this.secondsLeft(expires));
      }
    }

    // Only the curated list grants trust. Old age and no threat match do not.
    return trusted
      ? verdict('safe', 'trusted-list', 'trusted-host', this.secondsLeft(expires))
      : verdict('unknown', 'none', 'unverified-host', this.secondsLeft(expires));
  }

  secondsLeft(expires) {
    return Math.max(0, Math.floor((expires - this.now()) / 1000));
  }

  async cached(key, deadline, load) {
    const cached = this.cache.get(key);
    if (cached && cached.expires > this.now()) return cached;
    this.cache.delete(key);
    // Race each lookup against the same deadline. A late result cannot enter the cache.
    const result = await Promise.race([load(), deadline]);
    const entry = { ...result, expires: this.now() + result.cacheSeconds * 1000 };
    if (result.cacheSeconds > 0 && this.maxEntries > 0) {
      if (this.cache.size >= this.maxEntries) this.cache.delete(this.cache.keys().next().value);
      this.cache.set(key, entry);
    }
    return entry;
  }
}
