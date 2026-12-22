import { httpServerHandler } from 'cloudflare:node';
import { DurableObject, env } from 'cloudflare:workers';
import { configuredApp } from './config.mjs';
import { recordReport } from './reports.mjs';

export class ReportStore extends DurableObject {
  record(hostname) {
    recordReport(this.ctx.storage.kv, hostname);
  }
}

const handler = httpServerHandler(configuredApp(env));

export default {
  async fetch(request, bindings, context) {
    if (request.method === 'POST' && new URL(request.url).pathname === '/check') {
      const key = request.headers.get('cf-connecting-ip') ?? 'local';
      if (!(await bindings.CHECK_RATE_LIMIT.limit({ key })).success) {
        return Response.json({ error: 'too many requests' }, {
          status: 429, headers: { 'cache-control': 'no-store' },
        });
      }
    }
    return handler.fetch(request, bindings, context);
  },
};
