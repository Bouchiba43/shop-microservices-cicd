#!/usr/bin/env bash
# Scan one image with Trivy and fail if it has a CRITICAL flaw that can be fixed.
#
#   ci/scan.sh --prepare                    download the database, once per build
#   VERSION=1.0.42 ci/scan.sh order-service scan bouchibaahmed/tp-order:1.0.42
#
# The report (HIGH and CRITICAL) is written to reports/trivy-<service>.txt.
set -euo pipefail

TRIVY_IMAGE=aquasec/trivy:0.76.2

# A named volume and no folder of the workspace: on a Jenkins agent that runs in
# a container, the Docker engine cannot see the agent's files.
trivy() {
  docker run --rm -v trivy-cache:/root/.cache \
    -v /var/run/docker.sock:/var/run/docker.sock "$@"
}

if [ "${1:-}" = --prepare ]; then
  # On a slow network, continue with the database of a previous build. Without
  # any database the scans fail, so nothing is published unchecked.
  trivy "$TRIVY_IMAGE" image --download-db-only --quiet --timeout "${TRIVY_DB_TIMEOUT:-3m}" ||
    echo "WARNING: the Trivy database could not be updated" >&2
  exit 0
fi

service=${1:?usage: ci/scan.sh --prepare | <service>}
image=${DOCKER_NAMESPACE:-bouchibaahmed}/tp-${service%-service}:${VERSION:?set VERSION}
report=reports/trivy-$service.txt
mkdir -p reports

# --cache-backend memory lets several scans run at the same time.
status=0
trivy --entrypoint sh "$TRIVY_IMAGE" -c '
  trivy image --quiet --skip-db-update --cache-backend memory --scanners vuln \
    --ignore-unfixed --severity HIGH,CRITICAL --format json --output /tmp/scan.json "$1" || exit 2
  trivy convert --quiet --format table /tmp/scan.json || exit 2
  trivy convert --quiet --severity CRITICAL --exit-code 10 --output /dev/null /tmp/scan.json
' scan "$image" > "$report" || status=$?

case $status in
  0) echo "PASSED: $image has no fixable CRITICAL flaw" >> "$report" ;;
  10) echo "FAILED: $image has fixable CRITICAL flaws" >> "$report" ;;
  *) echo "FAILED: $image could not be scanned" >> "$report" ;;
esac
cat "$report"
exit "$status"
