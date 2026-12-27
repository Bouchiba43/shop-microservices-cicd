# Dashboard and API gateway. Copies dashboard/dist: run `pnpm build` in
# dashboard/ first.
FROM nginxinc/nginx-unprivileged:alpine
USER root
RUN apk upgrade --no-cache
USER nginx
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION} APP_ENV=local
# nginx needs full names in Kubernetes: SERVICE_DOMAIN is set there, and stays
# empty with Docker. The other variable makes nginx read the DNS server address.
ENV SERVICE_DOMAIN= NGINX_ENTRYPOINT_LOCAL_RESOLVERS=1
# nginx fills in the ${...} variables at startup.
COPY gateway/default.conf.template /etc/nginx/templates/
COPY dashboard/dist /usr/share/nginx/html

EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --start-interval=2s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/version || exit 1
