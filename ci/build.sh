#!/usr/bin/env bash
# Install and compile one part of the project. The result is in <part>/dist.
#
#   ci/build.sh order-service
#   ci/build.sh dashboard
set -euo pipefail
cd "$(dirname "$0")/../${1:?usage: ci/build.sh <service> | dashboard}"

if [ "$1" = dashboard ]; then
  pnpm install --frozen-lockfile
  pnpm build
else
  npm ci --prefer-offline --no-audit --no-fund
  npm run build
fi
