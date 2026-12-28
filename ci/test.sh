#!/usr/bin/env bash
# Run the unit or the HTTP tests of the five services.
#
#   ci/test.sh unit    reports in <service>/reports/unit.xml
#   ci/test.sh http    reports in <service>/reports/http.xml
#
# A failed test does not make this script fail: it is in the report, and Jenkins
# turns the build yellow. The script fails when tests could not run at all.
set -euo pipefail
cd "$(dirname "$0")/.."

kind=${1:-}
case $kind in
  unit) command=(npm test -- --maxWorkers=2) ;;
  # Some services have no HTTP tests.
  http) command=(npm run test:e2e -- --maxWorkers=2 --passWithNoTests) ;;
  *) echo "usage: ci/test.sh unit | http" >&2; exit 2 ;;
esac

broken=()
for service in catalog-service order-service stock-service notification-service query-service; do
  echo "==> $service"
  report=$service/reports/$kind.xml
  rm -f "$report"
  (cd "$service" && npm ci --prefer-offline --no-audit --no-fund && "${command[@]}") ||
    grep -q '<failure' "$report" 2> /dev/null ||
    broken+=("$service")
done

if [ "${#broken[@]}" -gt 0 ]; then
  echo "ERROR: the $kind tests could not run in: ${broken[*]}" >&2
  exit 1
fi
