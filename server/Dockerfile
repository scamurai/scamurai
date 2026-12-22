# From the repository root: docker build -f server/Dockerfile -t scamurai-link-reputation .
FROM node:22-alpine
WORKDIR /app
COPY server/package.json server/package-lock.json ./server/
RUN npm --prefix server ci --omit=dev --ignore-scripts
COPY server/src ./server/src
COPY lib/filter/data/blocked_domains.json ./lib/filter/data/blocked_domains.json
ENV NODE_ENV=production PORT=8080
EXPOSE 8080
USER node
CMD ["node", "server/src/server.mjs"]
