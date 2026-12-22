import blockedDomains from '../../lib/filter/data/blocked_domains.json' with { type: 'json' };
import { createApp } from './app.mjs';
import { ReputationChecker } from './reputation.mjs';
import { rdapLookup, safeBrowsingLookup } from './providers.mjs';
import { TRUSTED_DOMAINS, TRUSTED_HOSTS } from './trusted_domains.mjs';

export function configuredApp(env) {
  const apiKey = env.SAFE_BROWSING_API_KEY;
  const timeoutMs = Number(env.LOOKUP_TIMEOUT_MS ?? 450);
  if (!Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs > 500) {
    throw new Error('LOOKUP_TIMEOUT_MS must be an integer from 1 to 500');
  }
  return createApp({
    checker: new ReputationChecker({
      timeoutMs,
      lookup: apiKey ? safeBrowsingLookup(apiKey) : null,
      registration: env.RDAP_ENABLED === 'true' ? rdapLookup() : null,
      blockedDomains,
      trustedDomains: TRUSTED_DOMAINS,
      trustedHosts: TRUSTED_HOSTS,
    }),
    reports: env.REPORTS && env.REPORT_RATE_LIMIT ? {
      async allow(key) {
        const result = await env.REPORT_RATE_LIMIT.limit({ key });
        return result.success;
      },
      record(hostname) {
        return env.REPORTS.getByName('reports').record(hostname);
      },
    } : null,
    clientToken: env.CLIENT_TOKEN ?? '',
  });
}
