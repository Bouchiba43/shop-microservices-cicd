#!/usr/bin/env bash
# The platform on Kubernetes, in a local kind cluster.
#
#   k8s/k8s.sh up                             create the cluster
#   k8s/k8s.sh deploy staging|production TAG  deploy a version, and undo it if it fails
#   k8s/k8s.sh load TAG                       copy images from this PC instead of Docker Hub
#   k8s/k8s.sh agents                         let Jenkins run builds in the cluster
#   k8s/k8s.sh down                           delete the cluster and its data
set -euo pipefail
cd "$(dirname "$0")"

CLUSTER=shop
JENKINS_ENV=../jenkins/.env
IMAGES=(tp-catalog tp-order tp-stock tp-notification tp-query tp-gateway)
DOCKER_NAMESPACE=${DOCKER_NAMESPACE:-bouchibaahmed}

# Only this file is used, never ~/.kube/config: the script cannot reach another
# cluster by mistake.
export KUBECONFIG=${SHOP_KUBECONFIG:-$PWD/kubeconfig}

# In a pod of Jenkins, kubectl uses the account of the pod, and no file.
IN_POD=${KUBERNETES_SERVICE_HOST:+yes}
[ -z "$IN_POD" ] || unset KUBECONFIG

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
  check_network
}

# kind can report a ready cluster whose network does not work.
check_network() {
  kubectl -n kube-system rollout status daemonset/kube-proxy --timeout=60s > /dev/null 2>&1 &&
    kubectl -n kube-system rollout status deployment/coredns --timeout=60s > /dev/null 2>&1 && return

  if grep -q 'too many open files' <<< "$(kubectl -n kube-system logs -l k8s-app=kube-proxy --tail=20 2> /dev/null)"; then
    fail "This PC allows too few inotify instances for the cluster. Raise the limit until the next restart, then run the command again:
  sudo sysctl fs.inotify.max_user_instances=512"
  fi
  fail "The network of the cluster does not work: kubectl --kubeconfig k8s/kubeconfig -n kube-system get pods"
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
  [ -n "$IN_POD" ] || [ -f "$KUBECONFIG" ] || fail "Create the cluster first: make k8s-up"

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

# Replace the K8S_ settings of Jenkins with the lines given on stdin
jenkins_settings() {
  local content
  content=$(grep -v '^K8S_' "$JENKINS_ENV"; cat)
  # Same file, so that it stays readable by the current user only
  printf '%s\n' "$content" > "$JENKINS_ENV"
}

agents() {
  [ -f "$JENKINS_ENV" ] || fail "Start Jenkins first: make setup"
  up
  # The account of the deployments has rights in these two, so they come first.
  kubectl apply -f staging/namespace.yaml -f production/namespace.yaml > /dev/null
  kubectl apply -f agents/namespace.yaml -f agents/deployer.yaml > /dev/null

  # Kubernetes fills in the token a moment after the creation
  local token=''
  for _ in $(seq 20); do
    token=$(kubectl -n jenkins-agents get secret jenkins-token -o jsonpath='{.data.token}' | base64 -d)
    [ -z "$token" ] || break
    sleep 0.5
  done
  [ -n "$token" ] || fail "Kubernetes gave no token for Jenkins."

  jenkins_settings <<EOF
K8S_AGENTS=true
K8S_NETWORK=kind
K8S_TOKEN=$token
K8S_CA=$(kubectl config view --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
EOF
  say "Ready. Restart Jenkins to use it: make setup"
}

down() {
  kind delete cluster --name "$CLUSTER" --kubeconfig "$KUBECONFIG"
  rm -f "$KUBECONFIG"
  if [ -f "$JENKINS_ENV" ] && grep -q '^K8S_' "$JENKINS_ENV"; then
    jenkins_settings < /dev/null
    say "Restart Jenkins so that it stops using the cluster: make setup"
  fi
}

case ${1:-} in
  up) up ;;
  load) load "${2:-}" ;;
  deploy) deploy "${2:-}" "${3:-}" ;;
  agents) agents ;;
  down) down ;;
  *) fail "Use: k8s.sh up | load TAG | deploy staging|production TAG | agents | down" ;;
esac
