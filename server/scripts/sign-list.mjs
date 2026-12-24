import { createPrivateKey, createPublicKey, sign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import trustedSites from '../../lib/filter/data/trusted_websites.json' with { type: 'json' };
import { reportHostname } from '../src/reports.mjs';

function asset(path) {
  return readFileSync(new URL('../../lib/' + path, import.meta.url), 'utf8');
}

// Android parses the bundled file as decimal text. JSON.parse alone would
// allow 2.0 or 2e0 to be published while disabling updates in the same APK.
export function parseVersion(text) {
  const value = text.trim();
  const version = Number(value);
  if (!Number.isSafeInteger(version) || version < 1 || String(version) !== value) {
    throw new Error('Expected a positive decimal integer in lib/lists/version.json');
  }
  return version;
}

// Only the reviewed files from the checked-out branch are published.
export function readList() {
  return {
    version: parseVersion(asset('lists/version.json')),
    blockedDomains: JSON.parse(asset('filter/data/blocked_domains.json')),
    trustedSenders: JSON.parse(asset('filter/data/trusted_senders.json')),
  };
}

function validate({ version, blockedDomains, trustedSenders }) {
  if (!Number.isSafeInteger(version) || version < 1) throw new Error('Invalid list version');
  if (!Array.isArray(blockedDomains) || !blockedDomains.length ||
      new Set(blockedDomains).size !== blockedDomains.length) {
    throw new Error('Expected a nonempty list of unique domains');
  }
  for (const domain of blockedDomains) {
    if (typeof domain !== 'string' || reportHostname(JSON.stringify({ hostname: domain })) !== domain) {
      throw new Error('Expected a lowercase bare domain');
    }
    // Blocking a parent would also block all its trusted descendants.
    if (trustedSites.some(({ host, subdomains }) => host === domain ||
        host.endsWith('.' + domain) || (subdomains && domain.endsWith('.' + host)))) {
      throw new Error('Cannot block a trusted website');
    }
  }
  if (!Array.isArray(trustedSenders) || !trustedSenders.every((entry) =>
    ['sender', 'owner', 'source'].every((field) =>
      typeof entry?.[field] === 'string' && entry[field].trim()))) {
    throw new Error('Expected trusted senders with an owner and source');
  }
}

// Sign the exact UTF-8 bytes, before base64. The phone need not reproduce
// JSON.stringify's choice of escapes, whitespace or key order.
export function signList({ version, blockedDomains, trustedSenders }, privateKeyPem, publicKeyBase64) {
  const list = { version, blockedDomains, trustedSenders };
  validate(list);
  if (!privateKeyPem?.startsWith('-----BEGIN PRIVATE KEY-----')) {
    throw new Error('LIST_SIGNING_KEY must be a PKCS8 PEM');
  }
  const key = createPrivateKey(privateKeyPem);
  if (key.asymmetricKeyType !== 'ed25519') throw new Error('Expected an Ed25519 key');
  const { x } = createPublicKey(key).export({ format: 'jwk' });
  if (Buffer.from(x, 'base64url').toString('base64') !== publicKeyBase64) {
    throw new Error('Signing key does not match LIST_PUBLIC_KEY');
  }
  const bytes = Buffer.from(JSON.stringify(list));
  const envelope = JSON.stringify({
    payload: bytes.toString('base64'),
    signature: sign(null, bytes, key).toString('base64'),
  });
  if (Buffer.byteLength(envelope) > 262144) throw new Error('Signed list too large');
  return envelope;
}

export async function publishList(endpoint, body, request = fetch) {
  const url = new URL(endpoint);
  if (url.protocol !== 'https:' || url.pathname !== '/lists/v1' ||
      url.username || url.password || url.search || url.hash) {
    throw new Error('LIST_ENDPOINT must be the HTTPS URL of /lists/v1');
  }
  const response = await request(url, {
    method: 'PUT', headers: { 'content-type': 'application/json' },
    body, redirect: 'error', signal: AbortSignal.timeout(15000),
  });
  // The Worker checks versions atomically, including concurrent runs and retries.
  if (response.status === 409) throw new Error('Increase lib/lists/version.json for each update');
  if (!response.ok) throw new Error(`Publishing the signed list failed (HTTP ${response.status})`);
  const { version } = await response.json();

  // Check the same public download the phone uses, even on an idempotent retry.
  const download = await request(url, {
    method: 'GET', redirect: 'error', signal: AbortSignal.timeout(15000),
  });
  if (download.status !== 200 || !download.body) {
    throw new Error(`Reading the published list failed (HTTP ${download.status})`);
  }
  const expected = Buffer.from(body);
  let offset = 0;
  for await (const chunk of download.body) {
    if (!expected.subarray(offset, offset + chunk.length).equals(chunk)) {
      throw new Error('Worker served a different signed list');
    }
    offset += chunk.length;
  }
  if (offset !== expected.length) throw new Error('Worker served a truncated signed list');
  return version;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { LIST_ENDPOINT, LIST_SIGNING_KEY, LIST_PUBLIC_KEY } = process.env;
  const source = readList();
  const body = signList(source, LIST_SIGNING_KEY, LIST_PUBLIC_KEY);
  if (await publishList(LIST_ENDPOINT, body) !== source.version) {
    throw new Error('Worker did not acknowledge the signed version');
  }
  console.log(`Published signed list version ${source.version}`);
}
