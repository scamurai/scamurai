// Match the bare ASCII hosts found by lib/filter/link_finder.dart. Never
// extract a host from a URL or message: reject the entire report instead.
const HOSTNAME = /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/i;
const LOCAL_SUFFIX = /\.(localhost|local|internal|lan|home|onion)$/i;

export function reportHostname(body) {
  // JSON.parse collapses duplicate keys. A single hostname field cannot
  // contain a comma, including between two copies of the same field.
  if (body.includes(',')) return null;
  let input;
  try {
    input = JSON.parse(body);
  } catch {
    return null;
  }
  if (typeof input?.hostname !== 'string' || Object.keys(input).length !== 1) return null;
  const host = input.hostname.replace(/\.$/, '');
  if (host.length > 253 || !HOSTNAME.test(host) || LOCAL_SUFFIX.test(host)) return null;
  return host.toLowerCase();
}

// One synchronous read/update in the same Durable Object keeps concurrent
// submissions for a host together. Only the aggregate survives the request.
export function recordReport(kv, hostname, now = Date.now()) {
  const previous = kv.get(hostname);
  kv.put(hostname, {
    count: (previous?.count ?? 0) + 1,
    firstReportedAt: previous?.firstReportedAt ?? now,
    lastReportedAt: now,
  });
}
