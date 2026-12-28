FROM jenkins/jenkins:2.580.3-lts-jdk21

COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt

# ".override": replace the copy that is already in the Jenkins volume
COPY agent-secrets.groovy /usr/share/jenkins/ref/init.groovy.d/agent-secrets.groovy.override
COPY branches-job.groovy /usr/share/jenkins/ref/init.groovy.d/branches-job.groovy.override
USER root
RUN install -d -o jenkins -g jenkins -m 700 \
      /var/agent-secrets /var/agent-secrets/linux-agent /var/agent-secrets/docker-agent
USER jenkins

COPY jenkins.yaml /usr/share/jenkins/jenkins.yaml
ENV CASC_JENKINS_CONFIG=/usr/share/jenkins/jenkins.yaml \
    JAVA_OPTS="-Djenkins.install.runSetupWizard=false -Xmx1g"

HEALTHCHECK --interval=30s --timeout=5s --retries=3 --start-period=180s --start-interval=3s \
  CMD curl -fsS -o /dev/null http://localhost:8080/login
