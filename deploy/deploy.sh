#!/usr/bin/env bash
# Deploy one version of the shop, then check that it works.
#
#   VERSION=1.0.42 DB_PASSWORD=... deploy/deploy.sh staging|production
#
# Uses the images of Docker Hub and never builds. Fails if a container is not
# healthy or if deploy/smoke.mjs fails: the logs are then in reports/<env>.log.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "ERROR: $*" >&2; exit 1; }

env=${1:-}
case $env in
  staging | production) ;;
  *) fail "Use: deploy/deploy.sh staging|production" ;;
esac
[[ ${VERSION:-} =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Give the exact version in VERSION, for example 1.0.42."
[ -n "${DB_PASSWORD:-}" ] || fail "DB_PASSWORD is empty."
export VERSION DB_PASSWORD

compose() { docker compose --progress quiet --env-file "deploy/$env.env" -f deploy/compose.yml "$@"; }

# Keep the logs of the services, then stop.
failed() {
  mkdir -p reports
  { compose ps --all; compose logs --no-color --tail 200; } > "reports/$env.log" 2>&1 || true
  fail "$1 The logs of the services are in reports/$env.log"
}

echo "Downloading version $VERSION"
compose pull catalog-service order-service stock-service notification-service query-service gateway ||
  fail "The images of version $VERSION could not be downloaded. Nothing was changed in $env."

# Runs the migrations, starts the services and waits for the health checks.
echo "Starting $env"
compose up --detach --wait --wait-timeout 180 --no-build --remove-orphans ||
  failed "Version $VERSION did not start in $env."

# In the query-service container: it works the same way on a PC and on a Jenkins
# agent, which cannot reach the ports published on the PC.
compose exec -T -e VERSION -e EXPECTED_ENV="$env" query-service node --input-type=module - < deploy/smoke.mjs ||
  failed "Version $VERSION started in $env, but the smoke test failed."
echo "$env runs version $VERSION"
