# 1. faza: prenos Claude Code
FROM debian:stable-slim AS claude
ARG CLAUDE_VERSION=stable
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates
WORKDIR /tmp
RUN curl -fsSL https://claude.ai/install.sh | bash -s -- ${CLAUDE_VERSION} \
 && cp -L /root/.local/bin/claude /usr/local/bin/claude

# 2. faza: JDK
FROM amazoncorretto:25 AS jdk
RUN cp -RL /usr/lib/jvm/java-25-amazon-corretto /opt/corretto

# 3. faza: Maven
FROM maven:3-eclipse-temurin-25-noble AS maven

# Končni image
FROM debian:stable-slim
ARG UID=1000

RUN apt-get update \
 && apt-get install -y --no-install-recommends git \
 && rm -rf /var/lib/apt/lists/*

COPY --from=claude /usr/local/bin/claude /usr/local/bin/claude
COPY --from=claude /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=jdk /opt/corretto /opt/java/openjdk
COPY --from=maven /usr/share/maven /usr/share/maven
COPY managed-settings.json /etc/claude-code/managed-settings.json

RUN chmod 755 /etc/claude-code \
 && chmod 644 /etc/claude-code/managed-settings.json \
 && ln -s /opt/java/openjdk/bin/* /usr/local/bin/ \
 && ln -s /usr/share/maven/bin/mvn /usr/local/bin/mvn \
 && useradd -m -u ${UID} -s /bin/bash dev \
 && mkdir -p /home/dev/.claude /home/dev/.m2 /workspace \
 && chown dev:dev /home/dev/.claude /home/dev/.m2 /workspace

ENV JAVA_HOME=/opt/java/openjdk \
    SHELL=/bin/bash \
    CLAUDE_CONFIG_DIR=/home/dev/.claude \
    DISABLE_UPDATES=1

USER dev
WORKDIR /workspace

# Gradnja se ustavi, če katera od komponent ne deluje
RUN java -version && mvn -version && git --version && claude --version \
 && keytool -list -cacerts -storepass changeit > /dev/null \
 && test -r /etc/claude-code/managed-settings.json

ENTRYPOINT ["claude"]
