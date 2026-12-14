# Link-reputation server

T-2.4.1 ([#78](https://github.com/scamurai/scamurai/issues/78)). A small API: a URL goes in, `safe`, `malicious` or `unknown` comes out. The app asks it only about links its local blocklist does not know (T-2.4.2, #79). Message text never leaves the phone; only the URL is sent.

| Verdict | When |
|---|---|
| `malicious` | Google Safe Browsing lists the URL |
| `safe` | the host is an official domain in [`src/trusted_domains.mjs`](src/trusted_domains.mjs), and Safe Browsing does not list it |
| `unknown` | anything else, including when Safe Browsing does not answer in time |

"Not listed by Safe Browsing" alone is never `safe`: a phishing site made this morning is not listed yet. The app treats `unknown` as suspicious (HLD §2.2.2).

It is plain Node 22 with no dependencies, and it ships as a Docker image, so it runs on any host and the client can move it (HLD feedback: vendor lock-in). The Safe Browsing API key stays on the server, never in the app.

## API

```
POST /check   {"url": "https://example.com/a"}
GET  /check?url=https%3A%2F%2Fexample.com%2Fa
  200 {"verdict": "safe" | "malicious" | "unknown", "source": "...", "cacheSeconds": 300}
  400 the url is missing or not an http(s) link
  401 CLIENT_TOKEN is set and the X-Client-Token header is missing or wrong
GET  /health  200 {"ok": true}
```

`source` is `safe-browsing`, `trusted-list`, `none` or `lookup-failed`. The app may cache a verdict for `cacheSeconds`; the server caches it too, so a link sent to many people is looked up once.

The log has the host, the verdict and the time taken, never the full URL (it can hold personal codes).

## Settings

| Variable | Default | |
|---|---|---|
| `SAFE_BROWSING_API_KEY` | none | Without it only the trusted list is used and nothing is `malicious`. |
| `CLIENT_TOKEN` | none | When set, requests must send it as `X-Client-Token`. It keeps casual callers from using up the Safe Browsing quota; it is not a secret once it is in the APK. |
| `LOOKUP_TIMEOUT_MS` | `600` | Time limit for Safe Browsing. Keep it below the app's own limit. |
| `PORT` | `8080` | |

## Run and test

```sh
cd server
npm test                                    # unit and API tests, no network
SAFE_BROWSING_API_KEY=... npm start         # listens on :8080
npm run smoke -- http://localhost:8080      # the #78 check: test phishing URL malicious, gov.il safe
```

## Get a Safe Browsing key

1. In the [Google Cloud console](https://console.cloud.google.com/), create a project (for example `scamurai`).
2. APIs & Services → Library → enable **Safe Browsing API**.
3. APIs & Services → Credentials → Create credentials → API key. Restrict it to the Safe Browsing API.

Costs: the Safe Browsing Lookup API is free, but Google allows it for non-commercial use only. If the client sells or runs SafeSMS commercially, switch to Google's paid **Web Risk** API, which uses the same idea; only `safeBrowsingLookup` in `src/reputation.mjs` changes.

## Deploy

Any host that runs a Docker image works. Suggested: **Google Cloud Run** in `me-west1` (Tel Aviv), close to the phones. It scales to zero and has a monthly free tier, so a student project normally costs nothing, but Google requires a billing account on the project.

```sh
gcloud run deploy link-reputation \
  --source server \
  --region me-west1 \
  --allow-unauthenticated \
  --set-env-vars SAFE_BROWSING_API_KEY=...,CLIENT_TOKEN=...
npm --prefix server run smoke -- https://link-reputation-....run.app <CLIENT_TOKEN>
```

Staging and production (HLD §2.4) are two services with the same image and different settings, for example `link-reputation-staging` and `link-reputation`.

After deploying, put the address below and in the #78 issue.

| Environment | Address |
|---|---|
| Staging | _not deployed yet_ |
| Production | _not deployed yet_ |
