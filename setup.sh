#!/usr/bin/env bash
# Prepare and start Jenkins and the monitoring. Only Docker is needed.
#
#   ./setup.sh          create the settings if needed, then start everything
#   ./setup.sh stop     stop everything and keep the data
#   ./setup.sh remove   stop everything and delete the data of Jenkins and Grafana
#
# Safe to run again: it keeps the existing settings and data.
set -euo pipefail
cd "$(dirname "$0")"

ENV_FILE=jenkins/.env

say() { printf '\n==> %s\n' "$*"; }
fail() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
jenkins() { docker compose --project-directory jenkins -f jenkins/docker-compose.yml "$@"; }
monitoring() { docker compose --project-directory monitoring -f monitoring/docker-compose.yml "$@"; }

check_docker() {
  command -v docker > /dev/null || fail "Docker is not installed: https://docs.docker.com/get-docker/"
  docker info > /dev/null 2>&1 || fail "Docker is not running, or your user cannot use it."
  docker compose version > /dev/null 2>&1 || fail "Docker Compose v2 is missing: https://docs.docker.com/compose/install/"

  memory=$(docker info --format '{{.MemTotal}}')
  if [ "$((memory / 1000000000))" -lt 8 ]; then
    echo "WARNING: Docker has less than 8 GB of memory. Staging and production together may be too much."
  fi
}

random_password() { od -An -N16 -tx1 /dev/urandom | tr -d ' \n'; }

create_settings() {
  if [ -f "$ENV_FILE" ]; then
    echo "Using the existing $ENV_FILE"
    return
  fi

  local user='' token='' namespace=bouchibaahmed
  if [ -t 0 ]; then
    echo "Docker Hub is needed only to publish images. Press Enter to skip it."
    read -r -p "Docker Hub user name: " user
    if [ -n "$user" ]; then
      read -r -s -p "Read & Write token (hidden): " token
      echo
      namespace=$user
    fi
  fi
  case $user$token in
    *[!A-Za-z0-9._-]*) fail "The Docker Hub user name or token contains an unexpected character." ;;
  esac

  # Readable by the current user only
  (
    umask 077
    cat > "$ENV_FILE" <<EOF
JENKINS_ADMIN_USER=admin
JENKINS_ADMIN_PASSWORD=$(random_password)
DOCKERHUB_USERNAME=$user
DOCKERHUB_TOKEN=$token
DOCKER_NAMESPACE=$namespace
STAGING_DB_PASSWORD=$(random_password)
PRODUCTION_DB_PASSWORD=$(random_password)
JENKINS_PORT=8090
EOF
  )
  echo "Created $ENV_FILE with random passwords"
}

setting() { sed -n "s/^$1=//p" "$ENV_FILE"; }

# Address of the PC seen from the containers. Docker Desktop has no such address
# and forwards host.docker.internal to 127.0.0.1.
find_bridge() {
  if [ "$(docker info --format '{{.OperatingSystem}}')" = "Docker Desktop" ]; then
    echo 127.0.0.1
  else
    docker network inspect bridge --format '{{(index .IPAM.Config 0).Gateway}}'
  fi
}

# linux-agent uses up to 6 CPUs, or LINUX_AGENT_CPUS. Docker refuses to start it
# if the PC has fewer.
find_agent_cpus() {
  local wanted available
  wanted=$(setting LINUX_AGENT_CPUS)
  available=$(docker info --format '{{.NCPU}}')
  printf '%s\n' "${wanted:-6}" "$available" | sort -n | head -n 1
}

check_ports() {
  local port owner busy=''
  for port in "$@"; do
    (exec 3<> "/dev/tcp/127.0.0.1/$port") 2> /dev/null || continue
    owner=$(docker ps --filter "publish=$port" --format '{{.Label "com.docker.compose.project"}} {{.Names}}' | head -n 1)
    case $owner in
      shop-jenkins\ * | monitoring\ *) ;; # already started by this script
      *) busy="$busy
  - port $port is used by ${owner:-another program}" ;;
    esac
  done
  [ -z "$busy" ] || fail "Free these ports, then run the command again:$busy"
}

start() {
  say "Checking Docker"
  check_docker

  say "Settings"
  create_settings
  DOCKER_BRIDGE=$(find_bridge)
  LINUX_AGENT_CPUS=$(find_agent_cpus)
  SETTINGS_FINGERPRINT=$(cksum < "$ENV_FILE" | tr " " -)
  export DOCKER_BRIDGE LINUX_AGENT_CPUS SETTINGS_FINGERPRINT
  local port
  port=$(setting JENKINS_PORT)
  port=${port:-8090}
  check_ports "$port" 8025 9090 3000

  say "Starting Jenkins (the first time takes several minutes)"
  jenkins up --detach --build --wait --wait-timeout 300

  say "Starting Prometheus and Grafana"
  monitoring up --detach --wait --wait-timeout 120

  cat <<EOF

Ready.

  Jenkins      http://localhost:$port    user: $(setting JENKINS_ADMIN_USER), password: see $ENV_FILE
  Emails       http://localhost:8025
  Grafana      http://localhost:3000    admin / admin
  Prometheus   http://localhost:9090/targets

Next: open Jenkins, choose shop-pipeline, then Build Now.
EOF
  if [ -z "$(setting DOCKERHUB_TOKEN)" ]; then
    echo "Without a Docker Hub token, the pipeline stops when it publishes the images."
    echo "To add one, edit $ENV_FILE and run this command again."
  fi
}

stop() {
  # Compose wants the settings even to stop
  [ -f "$ENV_FILE" ] || fail "Nothing to stop: $ENV_FILE does not exist."
  monitoring down "$@"
  jenkins down "$@"
}

case ${1:-start} in
  start) start ;;
  stop) stop ;;
  remove)
    echo "This deletes the build history of Jenkins and the data of Prometheus and Grafana."
    read -r -p "Type yes to continue: " answer
    [ "$answer" = yes ] || fail "Nothing was deleted."
    stop --volumes
    ;;
  *) fail "Unknown command: $1. Use start, stop or remove." ;;
esac
