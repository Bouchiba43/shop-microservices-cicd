#!/usr/bin/env bash
# Check the code of the five services and of the dashboard with ESLint. It only
# checks: the command `npm run lint:fix` corrects the files.
#
# It continues after an error, to show the errors of all the parts at once.
set -euo pipefail
cd "$(dirname "$0")/.."

failed=()
for part in catalog-service order-service stock-service notification-service query-service; do
  echo "==> $part"
  (cd "$part" && npm ci --prefer-offline --no-audit --no-fund && npm run lint) || failed+=("$part")
done

echo "==> dashboard"
(cd dashboard && pnpm install --frozen-lockfile && pnpm lint) || failed+=(dashboard)

if [ "${#failed[@]}" -gt 0 ]; then
  echo "ERROR: ESLint failed in: ${failed[*]}" >&2
  exit 1
fi
