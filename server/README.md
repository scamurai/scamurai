# Hostname reputation

The [#130](https://github.com/scamurai/scamurai/issues/130) Worker checks one
full ASCII hostname per request. It never opens a reported site or follows
a redirect. The phone keeps the sender, message, scheme, port, path, query
and fragment local. Set the Android build's single `REPUTATION_ENDPOINT`
to the HTTPS base address to enable lookups. Without this address, the app
skips reputation lookups. [Signed list downloads](signed-lists.md) have
their own URL and work with reputation lookups off.

## API

```text
POST /check
Content-Type: application/json
{"hostname":"www.gov.il"}

200 {"verdict":"safe","source":"trusted-list","reason":"trusted-host","cacheSeconds":300}
GET /health → 200 {"ok":true}
```

The service lowercases the hostname and drops one trailing DNS dot. It
rejects full URLs, IPs, numbers, local names, query parameters, extra fields
and duplicate keys with 400. Bodies above 8 KiB receive 413. When configured,
`CLIENT_TOKEN` requires the `X-Client-Token` header. Keep secrets out of APKs.
Application logs contain only verdict, source and elapsed time.

**Rollout** — The previous `{"url":...}` contract is rejected. Update the
Worker and the client together. A mismatched version makes online checks
unavailable, which can hold legitimate messages as suspicious.

## Decision order

1. Check the bundled blocklist and trusted host lists. A blocklist hit is
   `malicious` and skips network calls. Only a trusted entry can become `safe`.
2. With a `SAFE_BROWSING_API_KEY` Worker secret, check [Safe Browsing v5](https://developers.google.com/safe-browsing/reference/rest/v5/urls/search).
   Google receives the HTTP and HTTPS roots constructed from the hostname.
   A match is `malicious`, including on trusted domains. This cannot detect a
   threat known only by its path.
3. With `RDAP_ENABLED=true`, use `tldts` to find the registrable domain,
   e.g. `shop.example.co.uk` becomes `example.co.uk`. Use the
   [IANA directory](https://data.iana.org/rdap/dns.json) to select the
   registry's HTTPS endpoint. Only the registrable domain goes to that
   registry. A registration or re-registration less than 30 days ago is
   `suspicious`. Renewal and contact dates do not count.
4. A missing registry or date contributes no evidence. This includes `.il`
   where the [registry listing](https://www.iana.org/domains/root/db/il.html)
   provides WHOIS only. Trusted entries retain their list status. Unverified
   hosts stay `unknown`. If IANA or the registry fails or times out, a trusted
   host still returns `safe` with `cacheSeconds: 0` so the next check retries
   the age lookup. A configured Safe Browsing failure or timeout still returns
   `unknown` even for a trusted entry.

The phone treats plain HTTP, nonstandard ports and shared sites as unverified.
Its trusted website list can still allow delivery for a trusted host, including
over HTTP or another port. A malicious verdict always wins. See the
[phone policy](../lib/filter/README.md#optional-incoming-link-reputation).
All lookups for one SMS share 650 ms. Both provider calls on the server share
`LOOKUP_TIMEOUT_MS` (450 ms by default, maximum 500). An isolate caches
Safe Browsing answers by hostname for Google's specified duration and
registration dates by domain for one day. Missing dates last five minutes.
Failures are retried. Cache entries never include an SMS or original URL.

### Reporting a website (#129)

The Report button ([#126](https://github.com/scamurai/scamurai/issues/126))
sends just the full ASCII hostname, including any subdomains. Keep the SMS,
sender number, scheme, port, path, query and fragment on the phone.

```text
POST /report
Content-Type: application/json
{"hostname":"pay.example.com"}

200 {"ok":true}
```

The Worker lowercases the name and removes one trailing dot. Invalid names,
IP addresses, extra fields and duplicate fields return 400. The same token
and body limits as `/check` apply. The separate report limit is 10 attempts
per IP per minute per Cloudflare location. A 429 means the report was
rate limited. Only show success after a 200.

The `REPORTS` Durable Object named `reports` stores one record per hostname
with `count`, `firstReportedAt` and `lastReportedAt` (Unix milliseconds).
The IP is used only for rate limiting. Reports never trigger a lookup or
automatically block a website.

Test with local Worker bindings from the repository root. Plain Node and
Docker have no Worker storage or rate limiter, so `/report` returns 503 there.

```sh
npx wrangler@4.173.1 dev --local --config server/wrangler.toml --port 8787
# In a second terminal
curl -i http://127.0.0.1:8787/report -H 'Content-Type: application/json' \
  --data '{"hostname":"pay.example.com"}'
```

## Run locally

```sh
npm --prefix server ci --ignore-scripts
npm --prefix server test
npm --prefix server start
# In a second terminal
npm --prefix server run smoke -- http://127.0.0.1:8080
docker build -f server/Dockerfile -t scamurai-link-reputation .
```

Plain Node and Docker use the bundled lists by default. The Worker config
enables RDAP. For a provider-free Worker smoke test, leave the Google key
unset and run `npx wrangler@4.173.1 dev --local --config server/wrangler.toml --var RDAP_ENABLED:false`.
The smoke checks a reserved blocked hostname, a trusted host and an unknown
host. Tests simulate both providers. No provider credentials are needed.

## Deployment

The Cloudflare Worker wraps the same Node HTTP app used by Docker. Workers
Free provides managed HTTPS and an edge runtime. Its per-IP binding limits
`POST /check` to approximately 60 requests per minute per Cloudflare location.
The [Free plan](https://developers.cloudflare.com/workers/platform/limits/)
caps daily requests and CPU usage. [Render Free](https://render.com/docs/free)
can run the Docker image, but idle spin-down makes it unsuitable for the
one-second app target. [Cloud Run](https://cloud.google.com/run/pricing)
supports the image and has a free allowance with usage-based billing.
[Cloudflare Node HTTP adapter documentation](https://developers.cloudflare.com/workers/runtime-apis/nodejs/http/).

The team Worker is `scamurai-link-reputation` at
[`scamurai-link-reputation.scamurai-project.workers.dev`](https://scamurai-link-reputation.scamurai-project.workers.dev).
It was deployed using Wrangler OAuth with the Scamurai project account and its
free `workers.dev` subdomain. Cloudflare can take a few minutes to provision
HTTPS for a new subdomain. The Worker runs without an upstream provider key.
The same deployment serves the app integration checks. During the final review
on 15 December 2026, the project account owner confirmed in **Billing →
Subscriptions** that Workers Free was active and the account had no payment
method on file. Wrangler confirmed the deployed version, a healthy HTTPS
endpoint, and an empty Worker secret list.

From the root of a reviewed checkout, use Node 22+ and sign in with an account
that can edit the project's Worker scripts and routes. Confirm that Wrangler
selects the Scamurai account before publishing.

```sh
npm --prefix server ci --ignore-scripts
npx wrangler@4.173.1 login --scopes user:read account:read workers:write workers_scripts:write workers_routes:write
npx wrangler@4.173.1 whoami
npx wrangler@4.173.1 deploy --config server/wrangler.toml --dry-run
npx wrangler@4.173.1 deploy --config server/wrangler.toml
team_endpoint=https://scamurai-link-reputation.scamurai-project.workers.dev
curl -fsS "$team_endpoint/health"
npm --prefix server run smoke -- "$team_endpoint"
```

For manual reputation testing only, set `REPUTATION_ENDPOINT` to the HTTPS
base URL. Release builds leave this unset. See the [release instructions](../docs/sprint-1-release.md)
for reports and [signed list updates](signed-lists.md) for the list URL.
If the team enables Google Safe Browsing for non-commercial use, enter its key
at the prompt for `npx wrangler@4.173.1 secret put SAFE_BROWSING_API_KEY
--config server/wrangler.toml`. Keep API tokens and `.dev.vars` out of Git.
After any change, repeat the smoke from the target network and the Android
SMS arrival-to-decision measurement. They measure different paths.

## Recommended GitHub Actions deployment

The Worker was deployed directly through Wrangler. The GitHub organization
installation listing showed no Cloudflare GitHub App, and the repository had no
configured webhooks. Use one deployment path to avoid publishing competing
versions. A manually dispatched workflow on protected `develop` keeps the
current approval and GitFlow process.

Create a team-owned Cloudflare API token scoped to the single project
account, with only permissions needed to edit the existing Worker and its
route. Put the token in the GitHub Actions environment secret
`CLOUDFLARE_API_TOKEN` and the account ID in the environment variable
`CLOUDFLARE_ACCOUNT_ID`. Restrict that environment to protected `develop` and
enable required reviewers if the GitHub plan supports them for private
repositories. If environment secrets and branch restrictions are unavailable
under the project's plan, keep the manual Wrangler workflow. Keep the
optional reputation provider credential in Cloudflare's runtime secrets and
use separate credentials for deployment. [Cloudflare GitHub Actions guide](https://developers.cloudflare.com/workers/ci-cd/external-cicd/github-actions/),
[GitHub private repository environment availability](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

The following workflow is a template for review. It is inactive.

```yaml
name: Deploy reputation service
on:
  workflow_dispatch:
permissions:
  contents: read
concurrency:
  group: reputation-production
  cancel-in-progress: false
jobs:
  deploy:
    if: github.ref == 'refs/heads/develop'
    runs-on: ubuntu-latest
    environment: reputation-production
    steps:
      - uses: actions/checkout@fbc6f3992d24b796d5a048ff273f7fcc4a7b6c09 # v5
        with:
          persist-credentials: false
      - uses: actions/setup-node@49933ea5288caeca8642d1e84afbd3f7d6820020 # v4
        with:
          node-version: 22
      - run: npm --prefix server ci --ignore-scripts
      - run: npm --prefix server test
      - run: npx --yes wrangler@4.173.1 deploy --config server/wrangler.toml
        env:
          CLOUDFLARE_ACCOUNT_ID: ${{ vars.CLOUDFLARE_ACCOUNT_ID }}
          CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
      - run: npm --prefix server run smoke -- https://scamurai-link-reputation.scamurai-project.workers.dev
```

## Historical Sprint 1 preview verification

On 15 December 2026, the free Cloudflare development preview at
`https://scamurai-link-reputation.brief-tornado.workers.dev` returned all 30
expected verdicts in one run from the development machine without an upstream
provider key. HTTPS round-trip p95 was 240 ms and the maximum was 895 ms on
the first request. The preview expires unless claimed. The app's SMS timing
must be measured separately.

## Historical Sprint 1 deployment verification

The team account deployed version `70d8ab67-c1b5-4c5e-b557-5003f14b6079`
from source commit `3323769` on 15 December 2026. After HTTPS activated,
`GET /health` returned 200 and the service returned every expected verdict
in 30 HTTPS checks from the development machine. HTTP round-trip p95 was
196 ms and the maximum was 448 ms. A separate POST using a hostname from the
reviewed scam blocklist returned `malicious`. The service never visited it.

## Reviewed legitimate links from Sprint 1

The exact-host list includes KSP's [storefront](https://ksp.co.il/) and
`dsdoc.ksp.co.il`, whose distinct DNS record points to the same
`ksp.co.il.cdn.cloudflare.net` site and whose HTTPS certificate verifies
for the hostname. It also includes Mercantile's
[public banking site](https://www.mercantile.co.il/private/digital-channels/services/sms-services/).
That entry covers only `www.mercantile.co.il`. The bank's
`links.private.mercantile.co.il` host delegates to
[AppsFlyer OneLink](https://support.appsflyer.com/marketers/docs/brand-onelink-with-your-domain)
and can redirect. The phone treats shared link services and plain HTTP URLs as unverified. Offline
rules, saved-contact handling, and the app's outage and timeout policy continue to apply. The server never follows
a link to resolve its destination.

With the existing Android filter against a local instance of the revised
server, the original 44-message corpus delivered 9/21 legitimate samples
(previously 7/21) and continued to block 23/23 unsafe samples. This is a
policy check on the existing corpus. The 12 remaining legitimate messages
include opaque redirects, shared tracking platforms and plain HTTP URLs.
