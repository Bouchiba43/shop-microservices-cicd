#!/bin/sh
# Start the agent as jenkins, with access to the Docker socket. The group that
# owns the socket is different on each PC, so it is read here.
set -eu
export HOME=/home/jenkins
exec setpriv --reuid jenkins --regid jenkins \
  --groups "$(id -g jenkins),$(stat -c %g /var/run/docker.sock)" jenkins-agent
