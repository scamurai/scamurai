import { httpServerHandler } from 'cloudflare:node';
import { env } from 'cloudflare:workers';
import { configuredApp } from './config.mjs';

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
