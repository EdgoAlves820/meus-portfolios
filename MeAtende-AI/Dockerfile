# MeAtende AI — imagem de produção (multi-stage, usuário não-root).
# Só entra na imagem: backend + frontend da allowlist (index/css/js/assets
# essenciais). Nada de standalone duplicado, preview, README, .env ou banco.
FROM node:20-alpine AS build
WORKDIR /app/server
COPY server/package*.json ./
RUN npm ci
COPY server/prisma ./prisma
RUN npx prisma generate && npm prune --omit=dev

FROM node:20-alpine
ENV NODE_ENV=production \
    HOST=0.0.0.0 \
    PORT=3000 \
    PUBLIC_DIR=/app/public \
    DATABASE_URL=file:/data/meatende.db
WORKDIR /app/server

COPY --from=build /app/server/node_modules ./node_modules
COPY server/package.json ./package.json
COPY server/prisma ./prisma
COPY server/src ./src

# Frontend (allowlist; config.js é injetado pelo backend em modo api)
COPY index.html /app/public/index.html
COPY css /app/public/css
COPY js /app/public/js
COPY assets/favicon.svg /app/public/assets/favicon.svg
COPY assets/fonts/plus-jakarta-sans-latin.woff2 /app/public/assets/fonts/plus-jakarta-sans-latin.woff2

RUN mkdir -p /data && chown -R node:node /data /app
VOLUME ["/data"]
EXPOSE 3000
USER node

# migrate+seed idempotentes a cada start (seed não recria admin/catálogo).
CMD ["sh", "-c", "npx prisma migrate deploy && node prisma/seed.js && node src/index.js"]
