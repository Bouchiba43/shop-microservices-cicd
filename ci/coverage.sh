#!/usr/bin/env bash
# Measure the coverage of the five services. The reports for Jenkins are in
# <service>/coverage/cobertura-coverage.xml.
#
# A failed test does not make this script fail: ci/test.sh reports it. The script
# fails when there is no coverage report.
set -euo pipefail
cd "$(dirname "$0")/.."

for service in catalog-service order-service stock-service notification-service query-service; do
  echo "==> $service"
  report=$service/coverage/cobertura-coverage.xml
  rm -f "$report"
  (cd "$service" && npm ci --prefer-offline --no-audit --no-fund && npm run test:cov -- --maxWorkers=2) ||
    [ -f "$report" ]
done
