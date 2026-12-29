#!/usr/bin/env bash
# Test the built images together, with a real PostgreSQL and Kafka.
#
#   VERSION=1.0.42 ci/integration.sh
#
# Starts a temporary stack, runs ci/integration.test.mjs inside its network, then
# removes everything. The JUnit report is reports/integration.xml.
set -euo pipefail
cd "$(dirname "$0")/.."

export VERSION=${VERSION:?set VERSION}
# Only for this temporary database, which publishes no port
export DB_PASSWORD=integration
project=shop-it-${BUILD_NUMBER:-local}
compose() {
  docker compose --progress quiet -p "$project" -f deploy/compose.yml -f ci/compose.integration.yml "$@"
}

cleanup() {
  status=$?
  trap - EXIT INT TERM
  if [ "$status" -ne 0 ]; then
    mkdir -p reports
    compose logs --no-color --tail 200 > reports/integration.log 2>&1 || true
    echo "Failed. The logs of the services are in reports/integration.log" >&2
  fi
  compose down --volumes --remove-orphans --timeout 5 > /dev/null 2>&1 || true
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p reports
rm -f reports/integration.*
echo "Starting the temporary stack $project"
compose up --detach --wait --wait-timeout 120 --no-build --quiet-pull

# Runs in the query-service container: no port has to be published, and it works
# the same way on a PC and on a Jenkins agent.
compose exec -T -e VERSION query-service node --input-type=module \
  --test-reporter=spec --test-reporter-destination=stderr \
  --test-reporter=junit --test-reporter-destination=stdout \
  - < ci/integration.test.mjs > reports/integration.xml
