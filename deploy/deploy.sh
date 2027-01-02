#!/usr/bin/env bash
# Deploy one version of the shop, then check that it works.
#
#   VERSION=1.0.42 DB_PASSWORD=... deploy/deploy.sh staging|production
#
# Uses the images of Docker Hub and never builds. Fails if a container is not
# healthy or if deploy/smoke.mjs fails: the logs are then in reports/<env>.log.
#
# In production, it first saves the database, and a failure brings back the version
# that was running. The script still fails, so that the build is red.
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

# Runs the migrations, starts the services, waits for the health checks, then runs
# the smoke test. It runs in the query-service container: this works the same way on
# a PC and on a Jenkins agent, which cannot reach the ports published on the PC.
start() {
  compose up --detach --wait --wait-timeout 180 --no-build --remove-orphans &&
    compose exec -T -e VERSION -e EXPECTED_ENV="$env" query-service node --input-type=module - < deploy/smoke.mjs
}

save_logs() {
  mkdir -p reports
  { compose ps --all; compose logs --no-color --tail 200; } > "reports/$env.log" 2>&1 || true
}

# Keeps the last five backups, in a volume of the environment.
backup() {
  compose up --detach --wait --no-recreate postgres &&
    compose exec -T -e NAME="$(date -u +%Y%m%d-%H%M%S)-before-$VERSION.dump" postgres sh -euc '
      cd /backups
      pg_dump -U postgres -Fc -f "$NAME.part" tp_microservices
      mv "$NAME.part" "$NAME"
      ls -1 *.dump | sort -r | tail -n +6 | xargs -r rm --
      echo "Database saved: $NAME"'
}

echo "Downloading version $VERSION"
compose pull catalog-service order-service stock-service notification-service query-service gateway ||
  fail "The images of version $VERSION could not be downloaded. Nothing was changed in $env."

previous=
if [ "$env" = production ]; then
  # The tag of the running gateway. Empty for the first deployment.
  previous=$(compose ps --all --format '{{.Image}}' gateway | sed -n '1s/.*://p')
  if [ -n "$previous" ]; then
    echo "Production runs version $previous"
    backup || fail "The database could not be saved. The version of $env was not changed."
  fi
fi

echo "Starting version $VERSION in $env"
if start; then
  echo "$env runs version $VERSION"
  exit 0
fi

save_logs
problem="Version $VERSION failed in $env. The logs of the services are in reports/$env.log."
if [ -z "$previous" ] || [ "$previous" = "$VERSION" ]; then
  fail "$problem"
fi

echo "$problem Going back to version $previous" >&2
failed=$VERSION
VERSION=$previous
start || fail "Version $failed failed, and version $previous did not come back. Production needs a repair."
fail "Version $failed failed. Production runs version $previous again."
