FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09

ARG DEBIAN_FRONTEND=noninteractive
ARG RUNNER_VERSION=2.339.1
ARG RUNNER_SHA256=54f810059f43463d2caf9d57fec2fc04fab8f57fd207c6d77be57ff7f07ba11f

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl git gzip libatomic1 libicu74 libkrb5-3 libssl3t64 tar \
        gnupg \
    && install -m 0755 -d /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc \
    && chmod a+r /etc/apt/keyrings/docker.asc \
    && printf '%s\n' \
        'Types: deb' \
        'URIs: https://download.docker.com/linux/ubuntu' \
        'Suites: noble' \
        'Components: stable' \
        'Architectures: amd64' \
        'Signed-By: /etc/apt/keyrings/docker.asc' \
        > /etc/apt/sources.list.d/docker.sources \
    && apt-get update \
    && apt-get install -y --no-install-recommends docker-ce-cli \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid 10001 runner \
    && useradd --uid 10001 --gid 10001 --create-home --shell /bin/bash runner \
    && install -d -o runner -g runner /runner-state \
    && curl -fsSL "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz" -o /tmp/actions-runner.tar.gz \
    && echo "${RUNNER_SHA256}  /tmp/actions-runner.tar.gz" | sha256sum --check --status \
    && tar -xzf /tmp/actions-runner.tar.gz -C /runner-state \
    && chown -R runner:runner /runner-state \
    && rm -f /tmp/actions-runner.tar.gz

COPY --chmod=0755 entrypoint.sh /usr/local/bin/runner-entrypoint
COPY --chmod=0755 register-runner.sh /usr/local/bin/register-runner

USER runner:runner
WORKDIR /runner-state
ENTRYPOINT ["/usr/local/bin/runner-entrypoint"]
