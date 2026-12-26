# syntax=docker/dockerfile:1

FROM debian:bookworm-slim

ARG NODE_MAJOR=26
ARG TARGETARCH

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    HOME=/config \
    XDG_CONFIG_HOME=/config/.config \
    XDG_DATA_HOME=/config/.local/share \
    XDG_CACHE_HOME=/config/.cache \
    AGY_CLI_DISABLE_AUTO_UPDATE=true \
    PUID=1000 \
    PGID=1000 \
    TZ=UTC \
    AGY_WAIT_FOR_LOGIN=true \
    AGY_LOGIN_POLL_INTERVAL=5

# Base developer utilities, Python 3, tini, gosu, and locale support
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    ca-certificates \
    curl \
    git \
    gnupg \
    gosu \
    jq \
    less \
    locales \
    nano \
    openssh-client \
    procps \
    python3 \
    python3-pip \
    python3-venv \
    ripgrep \
    tar \
    tini \
    tzdata \
    unzip \
    xz-utils \
    && sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen \
    && locale-gen \
    && rm -rf /var/lib/apt/lists/*

# Install Node.js LTS (NodeSource), GitHub CLI (gh), and Google Cloud CLI (gcloud) for both amd64 and arm64
RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
       | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" \
       > /etc/apt/sources.list.d/nodesource.list \
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
       -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
       > /etc/apt/sources.list.d/github-cli.list \
    && curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg \
       | gpg --dearmor -o /etc/apt/keyrings/cloud.google.gpg \
    && chmod go+r /etc/apt/keyrings/cloud.google.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" \
       > /etc/apt/sources.list.d/google-cloud-sdk.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends nodejs gh google-cloud-cli \
    && rm -rf /var/lib/apt/lists/* \
    && CLOUDSDK_CONFIG=/tmp/gcloud-check gcloud --version \
    && rm -rf /tmp/gcloud-check

# Avoid Git dubious-ownership errors on NAS bind mounts
RUN git config --system --add safe.directory '*'

# Install Antigravity CLI (agy) into /usr/local/libexec/agy via the official installer
# Pass --build-arg AGY_VERSION=<ver> in CI to bust the layer cache on new upstream releases
ARG AGY_VERSION=latest
RUN echo "Installing Antigravity CLI (expected version: ${AGY_VERSION})" \
    && mkdir -p /usr/local/libexec /tmp/agy-install-home \
    && HOME=/tmp/agy-install-home curl -fsSL https://antigravity.google/cli/install.sh \
       | HOME=/tmp/agy-install-home bash -s -- --dir /usr/local/libexec \
    && chmod 755 /usr/local/libexec/agy \
    && rm -rf /tmp/agy-install-home /root/.cache/antigravity /root/.local/bin/agy \
    && /usr/local/libexec/agy --version

# Install privilege-dropping wrapper and entrypoint script
COPY agy-wrapper.sh /usr/local/bin/agy
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod 755 /usr/local/bin/agy /usr/local/bin/docker-entrypoint.sh \
    && mkdir -p /config /workspace

VOLUME ["/config", "/workspace"]
WORKDIR /workspace

HEALTHCHECK --interval=30s --timeout=10s --start-period=15s --retries=3 \
    CMD pgrep -f "remote-control serve" >/dev/null || exit 1

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/docker-entrypoint.sh"]
CMD ["serve"]
