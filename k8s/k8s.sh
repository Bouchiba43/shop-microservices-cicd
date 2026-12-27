#!/usr/bin/env bash
# The platform on Kubernetes, in a local kind cluster.
#
#   k8s/k8s.sh up                             create the cluster
#   k8s/k8s.sh deploy staging|production TAG  deploy a version, and undo it if it fails
#   k8s/k8s.sh load TAG                       copy images from this PC instead of Docker Hub
#   k8s/k8s.sh down                           delete the cluster and its data
set -euo pipefail
cd "$(dirname "$0")"

CLUSTER=shop
IMAGES=(tp-catalog tp-order tp-stock tp-notification tp-query tp-gateway)
DOCKER_NAMESPACE=${DOCKER_NAMESPACE:-bouchibaahmed}

# Only this file is used, never ~/.kube/config: the script cannot reach another
# cluster by mistake.
export KUBECONFIG=${SHOP_KUBECONFIG:-$PWD/kubeconfig}

say() { printf '==> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

check_tag() {
  [[ ${1:-} =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]] || fail "Give the version to use, for example 1.0.12."
  [ "$1" != latest ] || fail "Use an exact version, not latest."
}

up() {
  if grep -qx "$CLUSTER" <<< "$(kind get clusters 2> /dev/null)"; then
    kind export kubeconfig --name "$CLUSTER" --kubeconfig "$KUBECONFIG" --quiet
    say "The cluster already exists"
  else
    (umask 077 && kind create cluster --config cluster.yaml --kubeconfig "$KUBECONFIG" --wait 120s)
  fi
}

load() {
  check_tag "${1:-}"
  local image images=()
  for image in "${IMAGES[@]}"; do
    images+=("$DOCKER_NAMESPACE/$image:$1")
  done
  kind load docker-image --name "$CLUSTER" "${images[@]}"
}

# name=revision of each application, one per line
revisions() {
  kubectl get deployments -l tier=app \
    -o jsonpath='{range .items[*]}{.metadata.name}={.metadata.annotations.deployment\.kubernetes\.io/revision}{"\n"}{end}'
}

wait_for_apps() {
  local name
  for name in $(kubectl get deployments -l tier=app -o name); do
    kubectl rollout status "$name" --timeout=120s > /dev/null || { echo "$name is not ready" >&2; return 1; }
  done
}

# The gateway answers with the expected version, and every service is healthy.
check_app() {
  local version
  for _ in $(seq 15); do
    version=$(kubectl exec deployment/gateway -- wget -q -T 5 -O - http://127.0.0.1:8080/version 2> /dev/null || true)
    if [[ $version == *"\"$1\""* ]] &&
      kubectl exec deployment/gateway -- wget -q -T 5 -O /dev/null http://127.0.0.1:8080/health 2> /dev/null; then
      echo "$version"
      return
    fi
    sleep 2
  done
  echo "The application does not answer correctly. Version: ${version:-none}" >&2
  return 1
}

# Back to the revisions given on stdin. An application that did not change is
# left alone: undoing it would bring back an even older version.
undo() {
  local name revision current
  current=$(revisions)
  while IFS='=' read -r name revision; do
    grep -qx "$name=$revision" <<< "$current" ||
      kubectl rollout undo "deployment/$name" --to-revision="$revision"
  done
}

deploy() {
  local env=${1:-} tag=${2:-} manifests before
  [ "$env" = staging ] || [ "$env" = production ] || fail "Choose staging or production."
  check_tag "$tag"
  [ -f "$KUBECONFIG" ] || fail "Create the cluster first: make k8s-up"

  # From here, every command works in the namespace of this environment only.
  kubectl() { command kubectl --namespace "$env" "$@"; }

  manifests=$(kubectl kustomize "$env" |
    sed -E "s#image: [^/ ]+/(tp-[a-z]+):dev\$#image: $DOCKER_NAMESPACE/\1:$tag#")

  kubectl apply -f "$env/namespace.yaml" > /dev/null
  if ! kubectl get secret database > /dev/null 2>&1; then
    # Created once: the database keeps the password of its first start.
    printf '%s' "${DB_PASSWORD:-$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')}" |
      kubectl create secret generic database --from-file=password=/dev/stdin > /dev/null
  fi

  # The first time, this includes a download of about 1 GB.
  say "Database and Kafka"
  kubectl apply -l tier=infra -f - <<< "$manifests" > /dev/null
  kubectl rollout status statefulset/postgres --timeout=600s > /dev/null
  kubectl rollout status deployment/kafka --timeout=600s > /dev/null

  say "Version $tag in $env"
  before=$(revisions)
  kubectl apply -f - <<< "$manifests" > /dev/null
  if wait_for_apps && check_app "$tag"; then
    say "$env runs version $tag"
    return
  fi

  kubectl get pods -l tier=app >&2
  [ -n "$before" ] || fail "Version $tag failed. There is no earlier version to go back to."
  say "Version $tag failed: going back"
  undo <<< "$before"
  wait_for_apps || fail "Version $tag failed, and so did going back."
  fail "Version $tag failed. $env runs the previous version again."
}

down() {
  kind delete cluster --name "$CLUSTER" --kubeconfig "$KUBECONFIG"
  rm -f "$KUBECONFIG"
}

case ${1:-} in
  up) up ;;
  load) load "${2:-}" ;;
  deploy) deploy "${2:-}" "${3:-}" ;;
  down) down ;;
  *) fail "Use: k8s.sh up | load TAG | deploy staging|production TAG | down" ;;
esac
