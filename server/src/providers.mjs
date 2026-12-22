// Neither provider ever fetches an SMS link. Safe Browsing accepts URLs, so
// construct both scheme roots from the already validated hostname alone.
export function safeBrowsingLookup(apiKey, { fetchImpl = fetch } = {}) {
  return async (host, signal) => {
    const endpoint = new URL('https://safebrowsing.googleapis.com/v5/urls:search');
    for (const scheme of ['https', 'http']) {
      endpoint.searchParams.append('urls', scheme + '://' + host + '/');
    }
    const response = await fetchImpl(endpoint, {
      headers: { 'X-Goog-Api-Key': apiKey }, redirect: 'error', signal,
    });
    if (!response.ok) throw new Error('Safe Browsing HTTP ' + response.status);
    const body = await response.json();
    const threats = body?.threats === undefined ? [] : body.threats;
    if (typeof body?.cacheDuration !== 'string' || !/^\d+(?:\.\d{1,9})?s$/.test(body.cacheDuration) ||
        !Array.isArray(threats) || threats.some((threat) =>
          typeof threat?.url !== 'string' || !threat.url ||
          !Array.isArray(threat.threatTypes) || !threat.threatTypes.length)) {
      throw new Error('Invalid Safe Browsing response');
    }
    const seconds = Number(body.cacheDuration.slice(0, -1));
    if (!Number.isSafeInteger(Math.floor(seconds))) throw new Error('Invalid cache duration');
    return { listed: threats.length > 0, cacheSeconds: seconds };
  };
}

const BOOTSTRAP = 'https://data.iana.org/rdap/dns.json';

// Resolve registry URLs from the IANA bootstrap only, never from a submitted
// hostname or from arbitrary links in a registry response.
export function rdapLookup({ fetchImpl = fetch, now = Date.now } = {}) {
  let services;
  let refreshAt = 0;
  return async (domain, signal) => {
    if (!services || now() >= refreshAt) {
      const response = await fetchImpl(BOOTSTRAP, { signal, redirect: 'error' });
      if (!response.ok) throw new Error('IANA HTTP ' + response.status);
      const registry = await response.json();
      const next = new Map();
      for (const [suffixes, urls] of registry.services) {
        const base = urls.find((url) => url.startsWith('https://'));
        if (base) for (const suffix of suffixes) next.set(suffix, base);
      }
      if (!next.size) throw new Error('Empty RDAP bootstrap');
      services = next;
      refreshAt = now() + 86_400_000;
    }

    let suffix = domain;
    while (suffix.includes('.') && !services.has(suffix)) {
      suffix = suffix.slice(suffix.indexOf('.') + 1);
    }
    const base = services.get(suffix);
    if (!base) return null;
    const endpoint = new URL('domain/' + encodeURIComponent(domain), base.replace(/\/?$/, '/'));
    const response = await fetchImpl(endpoint, {
      signal, redirect: 'error', headers: { Accept: 'application/rdap+json' },
    });
    if (response.status === 404) return null;
    if (!response.ok) throw new Error('RDAP HTTP ' + response.status);
    const record = await response.json();
    if (record.ldhName?.toLowerCase() !== domain) throw new Error('Mismatched RDAP domain');

    // Renewal, update and contact dates do not establish the age of a domain.
    let registered = null;
    for (const event of record.events ?? []) {
      if (!['registration', 'reregistration'].includes(event.eventAction)) continue;
      if (typeof event.eventDate !== 'string' ||
          !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$/i.test(event.eventDate)) {
        throw new Error('Invalid RDAP date');
      }
      const date = Date.parse(event.eventDate);
      if (!Number.isFinite(date) || date > now()) throw new Error('Invalid RDAP date');
      if (registered === null || date > registered) registered = date;
    }
    return registered;
  };
}
