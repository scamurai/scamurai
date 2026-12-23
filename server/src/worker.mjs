import { httpServerHandler } from 'cloudflare:node';
import { DurableObject, env } from 'cloudflare:workers';
import { configuredApp } from './config.mjs';
import { listResponse, publishList } from './lists.mjs';
import { recordReport } from './reports.mjs';

export class ReportStore extends DurableObject {
  record(hostname) {
    recordReport(this.ctx.storage.kv, hostname);
  }
}

export class ListStore extends DurableObject {
  current() {
    return this.ctx.storage.kv.get('current');
  }

  publish(next) {
    return publishList(this.ctx.storage.kv, next);
  }
}

const handler = httpServerHandler(configuredApp(env));

export default {
  async fetch(request, bindings, context) {
    const { pathname } = new URL(request.url);
    if (pathname === '/lists/v1') return listResponse(request, bindings);
    if (request.method === 'POST' && pathname === '/check') {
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
