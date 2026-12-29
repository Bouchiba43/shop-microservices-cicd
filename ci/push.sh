#!/usr/bin/env bash
# Push one image to Docker Hub. Jenkins gives the user name and the token.
#
#   VERSION=1.0.42 DOCKERHUB_USER=... DOCKERHUB_TOKEN=... ci/push.sh order-service
set -euo pipefail
cd "$(dirname "$0")/.."

service=${1:?usage: ci/push.sh <service> | gateway}
export VERSION=${VERSION:?set VERSION}

if [ -z "${DOCKERHUB_USER:-}" ] || [ -z "${DOCKERHUB_TOKEN:-}" ]; then
  echo "ERROR: no Docker Hub token. Set DOCKERHUB_USERNAME and DOCKERHUB_TOKEN in jenkins/.env, then run: make setup" >&2
  exit 1
fi

# A separate login for each image: several run at the same time, and the token
# must not stay on the agent.
DOCKER_CONFIG=$(mktemp -d)
export DOCKER_CONFIG
trap 'rm -rf "$DOCKER_CONFIG"' EXIT

printf '%s' "$DOCKERHUB_TOKEN" | docker login --username "$DOCKERHUB_USER" --password-stdin
docker compose -f docker-compose.prod.yml push "$service"
