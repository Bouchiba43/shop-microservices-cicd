#!/usr/bin/env bash
# Windows agent for Jenkins, in a virtual machine on this PC (Linux with KVM).
#
#   windows-agent/agent.sh start <Windows 10 ISO>   install, or start again (no ISO needed)
#   windows-agent/agent.sh stop                     switch it off and free its memory
#   windows-agent/agent.sh remove                   delete the virtual machine
#
# Jenkins must be running. The first start installs Windows without any question.
set -euo pipefail
cd "$(dirname "$0")"

NAME=shop-windows-agent
DATA=${XDG_DATA_HOME:-$HOME/.local/share}/$NAME
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/$NAME
JENKINS_ENV=../jenkins/.env
MEMORY_GB=${MEMORY_GB:-4}

JAVA_URL=https://cdn.azul.com/zulu/bin/zulu21.54.201-ca-jre21.0.13.1-win_x64.msi
JAVA_SHA256=dbff1d6b89068ea9d522f07b9d3fdd4f286caf4513c664f83172fb7e08d76991
NODE_URL=https://nodejs.org/dist/v22.24.0/node-v22.24.0-x64.msi
NODE_SHA256=ae552acceba3ea52df6bfd8be366d25acda0e50f18eebedb3e391dd374bafae7

say() { printf '==> %s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
vm() { virsh -q -c qemu:///session "$@"; }
setting() { sed -n "s/^$1=//p" "$JENKINS_ENV"; }

tf() {
  # First, because the first download can be longer than the timeout below
  terraform init -input=false -reconfigure -backend-config="path=$DATA/terraform.tfstate" > /dev/null
  # Fedora splits libvirt into several services. Terraform needs the single
  # entry point, which virtproxyd provides; it stops by itself when unused.
  if [ ! -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/libvirt/libvirt-sock" ] && command -v virtproxyd > /dev/null; then
    virtproxyd --daemon --timeout 120
  fi
  terraform "$1" -input=false -auto-approve \
    -var "windows_iso=$(cat "$DATA/windows-iso")" -var "setup_iso=$DATA/setup.iso" \
    -var "data_dir=$DATA/disk" -var "memory_gb=$MEMORY_GB" -var "running=${2:-true}"
}

# Download once, and check that the file is the expected one.
download() {
  local file=$CACHE/${1##*/}
  if ! echo "$2  $file" | sha256sum --check --status 2> /dev/null; then
    echo "Downloading ${1##*/}" >&2
    curl -fL --retry 3 --progress-bar -o "$file" "$1"
    echo "$2  $file" | sha256sum --check --status || fail "${1##*/} is not the expected file."
  fi
  echo "$file"
}

jenkins() {
  # The password goes through a pipe, so that it is not visible in the list of processes.
  curl -fsS -K <(printf 'user = "%s:%s"\n' "$(setting JENKINS_ADMIN_USER)" "$(setting JENKINS_ADMIN_PASSWORD)") \
    "http://localhost:$PORT/$1"
}

make_setup_iso() {
  local java node work
  java=$(download "$JAVA_URL" "$JAVA_SHA256")
  node=$(download "$NODE_URL" "$NODE_SHA256")
  [ -f "$DATA/password" ] || od -An -N12 -tx1 /dev/urandom | tr -d ' \n' > "$DATA/password"

  work=$(mktemp -d "$DATA/setup.XXXXXX")
  cp setup/*.ps1 "$work/"
  sed "s/@PASSWORD@/$(cat "$DATA/password")/" setup/autounattend.xml > "$work/autounattend.xml"
  cp "$java" "$work/java.msi"
  cp "$node" "$work/node.msi"
  # 10.0.2.2 is this PC, seen from the virtual machine
  printf 'http://10.0.2.2:%s' "$PORT" > "$work/agent-url.txt"
  jenkins computer/windows-agent/jenkins-agent.jnlp |
    sed -n 's/.*<application-desc[^>]*><argument>\([0-9a-f]*\)<.*/\1/p' | tr -d '\n' > "$work/agent-secret.txt"
  [ -s "$work/agent-secret.txt" ] || { rm -rf "$work"; fail "Jenkins gave no secret for windows-agent."; }

  xorriso -as mkisofs -quiet -J -r -V SHOPSETUP -o "$DATA/setup.iso" "$work" 2> /dev/null
  rm -rf "$work"
}

online() { [[ $(jenkins 'computer/windows-agent/api/json?tree=offline' || true) == *'"offline":false'* ]]; }

start() {
  local tool iso=${1:-} new=false limit=5
  for tool in terraform virsh xorriso curl; do
    command -v "$tool" > /dev/null || fail "$tool is not installed."
  done
  [ -w /dev/kvm ] || fail "KVM is not available for your user."
  [ -f "$JENKINS_ENV" ] || fail "Start Jenkins first: make setup"
  PORT=$(setting JENKINS_PORT)
  PORT=${PORT:-8090}
  jenkins api/json > /dev/null || fail "Jenkins does not answer on port $PORT."

  # The secrets of the agent are in these files: only for the current user.
  umask 077
  mkdir -p "$DATA/disk" "$CACHE"
  if [ -n "$iso" ]; then
    [ -f "$iso" ] || fail "$iso does not exist."
    realpath "$iso" > "$DATA/windows-iso"
  fi
  [ -f "$DATA/windows-iso" ] || fail "Give the Windows 10 ISO: make windows-agent ISO=/path/to/Win10.iso"

  if [ "$(vm domstate "$NAME" 2> /dev/null)" != running ]; then
    [ "$(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo)" -gt "$MEMORY_GB" ] ||
      fail "Not enough free memory: the virtual machine needs $MEMORY_GB GB."
    vm domstate "$NAME" > /dev/null 2>&1 || { new=true limit=60; }
    say "Preparing the setup disc"
    make_setup_iso
    say "Starting the virtual machine"
    tf apply true > "$DATA/terraform.log" 2>&1 || { tail -n 20 "$DATA/terraform.log" >&2; fail "Terraform did not work."; }
  fi

  [ "$new" = false ] || say "Installing Windows, Java and Node.js. This takes about 10 minutes."
  say "Waiting for the agent. To watch the screen: virt-viewer -c qemu:///session $NAME"
  local end=$((SECONDS + limit * 60))
  until online; do
    [ "$SECONDS" -lt "$end" ] || fail "The agent is still offline after $limit minutes."
    sleep 5
  done
  say "windows-agent is online"
}

stop() {
  vm domstate "$NAME" > /dev/null 2>&1 || fail "The virtual machine does not exist."
  vm shutdown "$NAME" > /dev/null 2>&1 || true
  for _ in $(seq 60); do
    [ "$(vm domstate "$NAME")" = "shut off" ] && { say "Switched off"; return; }
    sleep 2
  done
  fail "Windows did not switch off in 2 minutes."
}

remove() {
  [ -f "$DATA/terraform.tfstate" ] || fail "There is nothing to remove."
  tf destroy > "$DATA/terraform.log" 2>&1 || { tail -n 20 "$DATA/terraform.log" >&2; fail "Terraform did not work."; }
  rm -rf "$DATA"
  say "Removed. The Windows ISO and the downloads are kept."
}

case ${1:-} in
  start) start "${2:-}" ;;
  stop) stop ;;
  remove) remove ;;
  *) fail "Use: agent.sh start [ISO] | stop | remove" ;;
esac
