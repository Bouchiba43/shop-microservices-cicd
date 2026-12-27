# Runtime image of any of the five services:
#   docker build --build-arg SERVICE=order-service --build-arg PORT=3002 .
#
# It copies the compiled dist/ folder instead of compiling again, so the image
# contains exactly the files that were tested. Run `npm run build` first.

FROM node:22-alpine AS dependencies
ARG SERVICE
WORKDIR /app
COPY ${SERVICE}/package.json ${SERVICE}/package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund

FROM node:22-alpine
ARG SERVICE
ARG PORT
ENV NODE_ENV=production PORT=${PORT}
# Install system security fixes. npm is not needed at run time and brings its
# own vulnerable packages.
RUN apk upgrade --no-cache && \
    rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
           /usr/local/bin/corepack /opt/yarn-* /usr/local/bin/yarn /usr/local/bin/yarnpkg
# The services look for the gRPC contract in ../proto.
COPY proto/ /repo/proto/
WORKDIR /repo/${SERVICE}
COPY --from=dependencies /app/node_modules ./node_modules
COPY ${SERVICE}/dist ./dist

USER node
EXPOSE ${PORT}
HEALTHCHECK --interval=15s --timeout=5s --start-period=60s --start-interval=2s --retries=3 \
  CMD wget -q -O /dev/null "http://127.0.0.1:${PORT}/health" || exit 1
CMD ["node", "dist/main.js"]
