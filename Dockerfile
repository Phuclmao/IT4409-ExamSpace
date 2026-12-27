# Ảnh chạy ExamSpace: một tiến trình Node.js phục vụ API, Socket.IO và giao diện web.
# Build:  docker build -t examspace .
# Migration (khi cần): docker build --target build -t examspace-build .
#                      docker run --rm -e DATABASE_URL=... examspace-build npm run db:migrate

FROM node:22-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
COPY apps/api/package.json apps/api/
COPY apps/web/package.json apps/web/
COPY packages/shared/package.json packages/shared/
RUN npm ci --include=dev --no-audit --no-fund
COPY . .
ENV VITE_API_BASE_URL=/api/v1 VITE_SOCKET_URL="" VITE_BASE_PATH=/
RUN npm run db:generate && npm run build

FROM build AS prod-deps
RUN npm prune --omit=dev --no-audit --no-fund && mkdir -p apps/api/node_modules

FROM node:22-bookworm-slim AS runtime
WORKDIR /app/apps/api
ENV NODE_ENV=production \
    SERVE_WEB=true \
    PORT=3000 \
    NODE_EXTRA_CA_CERTS=/app/apps/api/assets/certs/supabase-prod-ca-2021.crt
COPY --from=prod-deps /app/package.json /app/package.json
COPY --from=prod-deps /app/node_modules /app/node_modules
COPY --from=prod-deps /app/apps/api/package.json ./package.json
COPY --from=prod-deps /app/apps/api/node_modules ./node_modules
COPY --from=build /app/apps/api/assets ./assets
COPY --from=build /app/apps/api/dist ./dist
COPY --from=build /app/apps/web/dist /app/apps/web/dist
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD ["node", "-e", "fetch('http://127.0.0.1:'+(process.env.PORT||3000)+'/api/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"]
CMD ["node", "dist/server.js"]
