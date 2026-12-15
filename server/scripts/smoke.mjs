const [base, mode] = process.argv.slice(2);
if (!base || (mode !== undefined && mode !== '--provider')) {
  console.error('Usage: npm run smoke -- <server URL> [--provider]');
  process.exit(64);
}

const cases = [
  ['https://il-post-delivery.example/', 'malicious'],
  ['https://www.gov.il/he/departments/ministry_of_health', 'safe'],
  ['https://unknown-reputation.invalid/', 'unknown'],
];
if (mode === '--provider') {
  cases.push(['http://testsafebrowsing.appspot.com/s/phishing.html', 'malicious']);
}

const elapsed = [];
let failed = false;
for (let round = 0; round < 10; round++) {
  for (const [url, expected] of cases) {
    const started = performance.now();
    try {
      const response = await fetch(new URL('/check', base), {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-client-token': process.env.CLIENT_TOKEN ?? '',
        },
        body: JSON.stringify({ url }),
        signal: AbortSignal.timeout(5000),
      });
      const body = await response.json();
      const ms = Math.round(performance.now() - started);
      const ok = response.ok && body.verdict === expected;
      elapsed.push(ms);
      failed ||= !ok;
      console.log(`${ok ? 'PASS' : 'FAIL'} ${expected}: ${body.verdict ?? response.status} in ${ms} ms`);
    } catch (error) {
      failed = true;
      console.error(`FAIL ${expected}: ${error.name}`);
    }
  }
}
elapsed.sort((a, b) => a - b);
if (elapsed.length) {
  const p95 = elapsed[Math.ceil(elapsed.length * 0.95) - 1];
  console.log(`HTTP round trips: ${elapsed.length}; p95 ${p95} ms; max ${elapsed.at(-1)} ms`);
}
process.exitCode = failed ? 1 : 0;
