import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { test } from 'node:test';
import { parseVersion, publishList, readList, signList } from '../scripts/sign-list.mjs';

const { privateKey, publicKey } = generateKeyPairSync('ed25519');
const pem = privateKey.export({ format: 'pem', type: 'pkcs8' });
const rawKey = Buffer.from(publicKey.export({ format: 'jwk' }).x, 'base64url').toString('base64');
const source = readList();

test('the version asset uses the same positive decimal format Android reads', () => {
  assert.equal(parseVersion('42\n'), 42);
  for (const value of ['2.0', '2e0', '02', '0x2', '"2"', '', '0', '-1', '9007199254740992']) {
    assert.throws(() => parseVersion(value), /version.json/);
  }
});

test('the signature covers the version and both lists, including non-ASCII names', () => {
  const list = {
    ...source,
    trustedSenders: [...source.trustedSenders, { sender: 'דואר', owner: 'Post', source: 'test' }],
  };
  const { payload, signature } = JSON.parse(signList(list, pem, rawKey));
  const data = Buffer.from(payload, 'base64');
  const sig = Buffer.from(signature, 'base64');
  assert.deepEqual(JSON.parse(data), list);
  assert.equal(verify(null, data, publicKey, sig), true);
  const tampered = Buffer.from(JSON.stringify({ ...list, version: list.version + 1 }));
  assert.equal(verify(null, tampered, publicKey, sig), false);
});

test('cannot sign with a missing or mismatched key', () => {
  assert.throws(() => signList(source, undefined, rawKey), /LIST_SIGNING_KEY/);
  assert.throws(() => signList(source, pem, Buffer.alloc(32).toString('base64')), /LIST_PUBLIC_KEY/);
});

test('rejects invalid source data and collisions with trusted hosts', () => {
  for (const version of [null, 0, -1, 1.5, '2', Number.MAX_SAFE_INTEGER + 1]) {
    assert.throws(() => signList({ ...source, version }, pem, rawKey), /version/);
  }
  for (const blockedDomains of [
    [], ['https://scam.example'], ['scam.example', 'scam.example'],
    ['gov.il'], ['secure.gov.il'], ['mercantile.co.il'], ['ksp.co.il'],
  ]) {
    assert.throws(() => signList({ ...source, blockedDomains }, pem, rawKey), /domain|trusted/);
  }
  const trustedSenders = [{ sender: 'Bank', owner: 'Bank' }];
  assert.throws(() => signList({ ...source, trustedSenders }, pem, rawKey), /source/);
  const large = { ...source, blockedDomains: Array.from({ length: 12000 }, (_, i) => i + '.scam.example') };
  assert.throws(() => signList(large, pem, rawKey), /too large/);
});

test('publishes only the signed envelope to the list endpoint and fails on conflicts', async () => {
  const endpoint = 'https://worker.example/lists/v1';
  const body = signList(source, pem, rawKey);
  const methods = [];
  const version = await publishList(endpoint, body, async (url, options) => {
    assert.equal(url.href, endpoint);
    methods.push(options.method);
    assert.equal(options.redirect, 'error');
    if (options.method === 'GET') {
      assert.equal(options.body, undefined);
      return new Response(body);
    }
    assert.deepEqual(options.headers, { 'content-type': 'application/json' });
    assert.equal(options.body, body);
    return Response.json({ version: source.version });
  });
  assert.deepEqual(methods, ['PUT', 'GET']);
  assert.equal(version, source.version);
  for (const bad of ['http://worker.example/lists/v1', endpoint + '?x=y', endpoint + '/other']) {
    await assert.rejects(publishList(bad, body, () => assert.fail()), /LIST_ENDPOINT/);
  }
  for (const status of [409, 503]) {
    await assert.rejects(publishList(endpoint, body, async () => new Response(null, { status })),
      status === 409 ? /version.json/ : /HTTP 503/);
  }
});

test('publication fails if phones cannot download the exact signed file', async () => {
  const endpoint = 'https://worker.example/lists/v1';
  const body = signList(source, pem, rawKey);
  for (const download of [
    new Response(null, { status: 404 }),
    new Response(body.slice(0, -1)),
    new Response(body + ' '),
    new Response('!' + body.slice(1)),
  ]) {
    const request = async (_, { method }) =>
      method === 'PUT' ? Response.json({ version: source.version }) : download;
    await assert.rejects(publishList(endpoint, body, request), /Reading|different|truncated/);
  }
});
