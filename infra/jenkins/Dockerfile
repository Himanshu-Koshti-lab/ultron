FROM maven:3.9.11-eclipse-temurin-21 AS maven
FROM docker:29.10.0-cli AS docker-cli
FROM jenkins/jenkins:2.580.3-jdk21
USER root
RUN apt-get update && apt-get install -y --no-install-recommends curl python3 && rm -rf /var/lib/apt/lists/*
COPY --from=maven /usr/share/maven /usr/share/maven
COPY --from=docker-cli /usr/local/bin/docker /usr/local/bin/docker
COPY --from=docker-cli /usr/local/libexec/docker/cli-plugins/docker-buildx /usr/local/libexec/docker/cli-plugins/docker-buildx
ENV PATH="/usr/share/maven/bin:${PATH}"
USER jenkins
RUN jenkins-plugin-cli --plugins workflow-aggregator pipeline-model-definition credentials-binding
COPY job.groovy /usr/share/jenkins/ref/init.groovy.d/delivery-job.groovy.override
COPY credentials.groovy /usr/share/jenkins/ref/init.groovy.d/nexus-credentials.groovy.override
