# The two Jenkins agents:
#   linux-agent    compiles and tests
#   docker-agent   the same, plus the Docker tools: builds images and deploys
# Built and started by jenkins/docker-compose.yml.

FROM jenkins/inbound-agent:3398.v6017b_7079644-2-jdk21 AS linux-agent
USER root
# Same Node.js version as the images of the services
COPY --from=node:22-trixie-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:22-trixie-slim /usr/local/lib/node_modules /usr/local/lib/node_modules
# pnpm is for the dashboard. The npm cache is a volume, so its folder must
# already belong to jenkins.
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx && \
    npm install --global --no-audit --no-fund --cache /tmp/npm pnpm@10 && \
    rm -rf /tmp/npm && \
    install -d -o jenkins -g jenkins /home/jenkins/.npm
USER jenkins

FROM linux-agent AS docker-agent
USER root
COPY --from=docker:29.10.2-cli /usr/local/bin/docker /usr/local/bin/docker
# Buildx and Compose
COPY --from=docker:29.10.2-cli /usr/local/libexec/docker/cli-plugins /usr/local/libexec/docker/cli-plugins
COPY --chmod=755 docker-agent.sh /usr/local/bin/docker-agent
# Starts as root only to read the group of the Docker socket, then becomes jenkins.
ENTRYPOINT ["docker-agent"]
