// Entry point: `node src/server.mjs`. Settings come from the environment:
//   PORT                   port to listen on (default 8080)
//   SAFE_BROWSING_API_KEY  Google Safe Browsing key; without it only the
//                          trusted list is used and nothing is "malicious"
//   CLIENT_TOKEN           optional; when set, requests must send it in the
//                          X-Client-Token header
//   LOOKUP_TIMEOUT_MS      time limit for Safe Browsing (default 600)
import { createApp } from './app.mjs';
import { ReputationChecker, safeBrowsingLookup } from './reputation.mjs';
import { TRUSTED_DOMAINS } from './trusted_domains.mjs';

const apiKey = process.env.SAFE_BROWSING_API_KEY ?? '';
if (!apiKey) {
  console.warn(
    'SAFE_BROWSING_API_KEY is not set: only the trusted list is used.',
  );
}

const checker = new ReputationChecker({
  lookup: apiKey
    ? safeBrowsingLookup(apiKey, {
        timeoutMs: Number(process.env.LOOKUP_TIMEOUT_MS ?? 600),
      })
    : null,
  trustedDomains: TRUSTED_DOMAINS,
});

const port = Number(process.env.PORT ?? 8080);
createApp({ checker, clientToken: process.env.CLIENT_TOKEN ?? '' }).listen(
  port,
  () => console.log(`Link-reputation server listening on port ${port}`),
);
