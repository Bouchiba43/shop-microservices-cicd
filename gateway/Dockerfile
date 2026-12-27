FROM node:22-alpine AS builder
WORKDIR /build
RUN npm install -g pnpm
COPY dashboard/package.json dashboard/pnpm-lock.yaml ./
RUN pnpm install --frozen-lockfile
COPY dashboard/ ./
RUN pnpm build

FROM nginx:alpine
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION APP_ENV=local
# The nginx image fills in ${APP_VERSION} and ${APP_ENV} at startup.
COPY gateway/default.conf.template /etc/nginx/templates/
COPY --from=builder /build/dist /usr/share/nginx/html
EXPOSE 80
