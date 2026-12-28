#!/usr/bin/env bash
# Measure the coverage of the five services. The reports for Jenkins are in
# <service>/coverage/cobertura-coverage.xml.
set -euo pipefail
cd "$(dirname "$0")/.."

for service in catalog-service order-service stock-service notification-service query-service; do
  echo "==> $service"
  (cd "$service" && npm ci --prefer-offline --no-audit --no-fund && npm run test:cov -- --maxWorkers=2)
done
