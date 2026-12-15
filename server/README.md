# Link reputation

The service implements [#78](https://github.com/scamurai/scamurai/issues/78).
The SMS app sends one URL per request over HTTPS and keeps the message on the
phone. The service checks the same bundled blocklist as the app, then an
optional Google Safe Browsing lookup. It never connects to the submitted host
or follows its redirects.

| Verdict | Decision |
|---|---|
| `malicious` | The hostname matches the bundled blocklist, or Safe Browsing reports a match |
| `safe` | The URL uses HTTPS on the standard port, its hostname is on the trusted list, and any configured upstream lookup completed without a match |
| `unknown` | The URL has no matching reputation entry, or the configured upstream lookup failed |

Use the provider-free mode for a demo or testing. Its knowledge is limited to
the reviewed bundled hosts. A Safe Browsing key enables broader detection for
[non-commercial use](https://developers.google.com/safe-browsing/v4/usage-limits).

## API

```text
POST /check
Content-Type: application/json
{"url":"https://example.com/path"}

200 {"verdict":"unknown","source":"none","cacheSeconds":300}
GET /health → 200 {"ok":true}
```

The API accepts HTTP(S) URLs and hostnames with optional paths. It rejects
credentials, IP literals, local hostnames, malformed URLs and URLs above
2,048 characters. Requests above 8 KiB receive a 413. A configured
`CLIENT_TOKEN` requires an `X-Client-Token` header. Public Android builds should
rely on ingress rate limiting since a token shipped in an APK is extractable.

Requests go in the POST body so ordinary access logs omit the URL. Application
logs contain verdict, source and elapsed time. URLs can still contain private
paths or queries. The service holds lookup cache entries in process memory,
drops fragments, and sends normalised URLs to Google only when enabled.

## Run locally

```sh
npm --prefix server test
npm --prefix server start
# In a second terminal
npm --prefix server run smoke -- http://127.0.0.1:8080
docker build -f server/Dockerfile -t scamurai-link-reputation .
```

The smoke uses the reserved bundled demonstration hostname, a trusted HTTPS
URL, and an unknown URL. Add `--provider` when a Safe Browsing key is configured
to test Google's phishing fixture as well. The CLI reads the optional
`CLIENT_TOKEN` from the environment. Use `LOOKUP_TIMEOUT_MS` for the upstream
budget (450 ms by default, maximum 500 ms). Node listens on `PORT`, default 8080.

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
The same deployment serves the app integration checks.

From the root of a reviewed checkout, use Node 22+ and sign in with an account
that can edit the project's Worker scripts and routes. Confirm that Wrangler
selects the Scamurai account before publishing.

```sh
npx wrangler@4.173.1 login --scopes user:read account:read workers:write workers_scripts:write workers_routes:write
npx wrangler@4.173.1 whoami
npx wrangler@4.173.1 deploy --config server/wrangler.toml --dry-run
npx wrangler@4.173.1 deploy --config server/wrangler.toml
team_endpoint=https://scamurai-link-reputation.scamurai-project.workers.dev
curl -fsS "$team_endpoint/health"
npm --prefix server run smoke -- "$team_endpoint"
```

Use the HTTPS base URL in the Android build's `REPUTATION_ENDPOINT` define.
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
      - run: npm --prefix server test
      - run: npx --yes wrangler@4.173.1 deploy --config server/wrangler.toml
        env:
          CLOUDFLARE_ACCOUNT_ID: ${{ vars.CLOUDFLARE_ACCOUNT_ID }}
          CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}
      - run: npm --prefix server run smoke -- https://scamurai-link-reputation.scamurai-project.workers.dev
```

## Preview verification

On 15 December 2026, the free Cloudflare development preview at
`https://scamurai-link-reputation.brief-tornado.workers.dev` returned all 30
expected verdicts in one run from the development machine without an upstream
provider key. HTTPS round-trip p95 was 240 ms and the maximum was 895 ms on
the first request. The preview expires unless claimed. The app's SMS timing
must be measured separately.

## Team deployment verification

The team account deployed version `70d8ab67-c1b5-4c5e-b557-5003f14b6079`
from source commit `3323769` on 15 December 2026. After HTTPS activated,
`GET /health` returned 200 and the service returned every expected verdict
in 30 HTTPS checks from the development machine. HTTP round-trip p95 was
196 ms and the maximum was 448 ms. A separate POST using a hostname from the
reviewed scam blocklist returned `malicious`. The service never visited it.
