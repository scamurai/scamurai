# Link-reputation server (issue #78). No dependencies: Node only.
#   docker build -t scamurai-link-reputation server
#   docker run -p 8080:8080 -e SAFE_BROWSING_API_KEY=... scamurai-link-reputation
FROM node:22-alpine
WORKDIR /app
COPY package.json ./
COPY src ./src
ENV NODE_ENV=production PORT=8080
EXPOSE 8080
USER node
CMD ["node", "src/server.mjs"]
