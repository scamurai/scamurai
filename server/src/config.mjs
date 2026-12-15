import blockedDomains from '../../lib/filter/data/blocked_domains.json' with { type: 'json' };
import { createApp } from './app.mjs';
import { ReputationChecker, safeBrowsingLookup } from './reputation.mjs';
import { TRUSTED_DOMAINS } from './trusted_domains.mjs';

export function configuredApp(env) {
  const apiKey = env.SAFE_BROWSING_API_KEY;
  const timeoutMs = Number(env.LOOKUP_TIMEOUT_MS ?? 450);
  if (!Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs > 500) {
    throw new Error('LOOKUP_TIMEOUT_MS must be an integer from 1 to 500');
  }
  return createApp({
    checker: new ReputationChecker({
      lookup: apiKey ? safeBrowsingLookup(apiKey, { timeoutMs }) : null,
      blockedDomains,
      trustedDomains: TRUSTED_DOMAINS,
    }),
    clientToken: env.CLIENT_TOKEN ?? '',
  });
}
