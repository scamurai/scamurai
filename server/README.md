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

From a checkout of the reviewed commit, use Node 22+ and the team's Cloudflare
account with permission to edit Workers. In the dashboard, enable a
`workers.dev` subdomain and stay on the Workers Free plan.

```sh
cd server
npx wrangler@4 login
npx wrangler@4 whoami
npx wrangler@4 deploy --dry-run
npx wrangler@4 deploy
# Optional for broader non-commercial coverage. Enter the key at the prompt.
npx wrangler@4 secret put SAFE_BROWSING_API_KEY
npm run smoke -- https://<worker>.<team-subdomain>.workers.dev
```

Use the URL Wrangler prints as the app's reputation endpoint. Set secrets in
Wrangler or the dashboard. Keep `.dev.vars` and API tokens out of Git. Repeat
the smoke after deployment from the target network, and run the Android
emulator timing check for the full SMS path. The HTTP smoke measures complete
request/response time and cannot replace the SMS arrival-to-decision metric.

| Environment | Address |
|---|---|
| Staging | Pending team Cloudflare access |
| Production | Pending team Cloudflare access |

## Preview verification

On 15 December 2026, the free Cloudflare development preview at
`https://scamurai-link-reputation.brief-tornado.workers.dev` returned all 30
expected verdicts in one run from the development machine without an upstream
provider key. HTTPS round-trip p95 was 240 ms and the maximum was 895 ms on
the first request. The preview expires unless claimed. The app's SMS timing
must be measured separately.
