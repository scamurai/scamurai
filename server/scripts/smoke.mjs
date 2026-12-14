// Checks a running server against the #78 "done when":
// the Safe Browsing test phishing URL is malicious and a known good URL safe.
//
//   npm run smoke -- https://your-server.example [client-token]
//   npm run smoke -- http://localhost:8080
const [base, token = ''] = process.argv.slice(2);
if (!base) {
  console.error('Usage: npm run smoke -- <server URL> [client token]');
  process.exit(64);
}

const cases = [
  ['http://testsafebrowsing.appspot.com/s/phishing.html', 'malicious'],
  ['https://www.gov.il/he/departments/ministry_of_health', 'safe'],
];

let failed = false;
for (const [url, expected] of cases) {
  const started = Date.now();
  const res = await fetch(new URL('/check', base), {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-client-token': token },
    body: JSON.stringify({ url }),
  });
  const body = await res.json().catch(() => ({}));
  const ms = Date.now() - started;
  const ok = res.ok && body.verdict === expected;
  failed ||= !ok;
  console.log(
    `${ok ? 'PASS' : 'FAIL'} ${url} -> ${body.verdict ?? `HTTP ${res.status}`} ` +
      `(expected ${expected}, ${ms} ms)`,
  );
}
process.exit(failed ? 1 : 0);
