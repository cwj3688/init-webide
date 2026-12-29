# syntax=docker/dockerfile:1

ARG CODE_SERVER_VERSION=4.151.0
FROM codercom/code-server:${CODE_SERVER_VERSION}-trixie

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG DEBIAN_FRONTEND=noninteractive
ARG TARGETARCH
ARG JAVA_VERSION=21
ARG NODE_MAJOR=24
ARG KUBECTL_VERSION=1.37.2

# Install base packages and prerequisites
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash-completion \
    ca-certificates \
    curl \
    git \
    gnupg \
    openssl \
    unzip \
    && rm -rf /var/lib/apt/lists/*

# Configure external APT repositories (HashiCorp, Docker, NodeSource) and install packages
RUN set -euo pipefail; \
    . /etc/os-release; \
    ARCH="$(dpkg --print-architecture)"; \
    install -m 0755 -d /etc/apt/keyrings; \
    curl -fsSL https://apt.releases.hashicorp.com/gpg | gpg --dearmor --yes -o /etc/apt/keyrings/hashicorp.gpg; \
    curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor --yes -o /etc/apt/keyrings/docker.gpg; \
    curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg; \
    chmod a+r /etc/apt/keyrings/*.gpg; \
    echo "deb [arch=${ARCH} signed-by=/etc/apt/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com ${VERSION_CODENAME} main" > /etc/apt/sources.list.d/hashicorp.list; \
    echo "deb [arch=${ARCH} signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian ${VERSION_CODENAME} stable" > /etc/apt/sources.list.d/docker.list; \
    echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" > /etc/apt/sources.list.d/nodesource.list; \
    apt-get update && apt-get install -y --no-install-recommends \
      terraform \
      docker-ce-cli \
      docker-buildx-plugin \
      docker-compose-plugin \
      "openjdk-${JAVA_VERSION}-jdk" \
      nodejs \
    && terraform --version \
    && docker --version \
    && docker compose version \
    && java -version \
    && node --version \
    && npm --version \
    && rm -rf /var/lib/apt/lists/*

# --- Helm 3 (with checksum verification enabled) ---
RUN set -euo pipefail; \
    curl -fsSL -o /tmp/get_helm.sh https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3; \
    chmod 0700 /tmp/get_helm.sh; \
    /tmp/get_helm.sh; \
    rm -f /tmp/get_helm.sh; \
    helm version

# --- Kubectl (multi-arch + SHA256 verification) ---
RUN set -euo pipefail; \
    ARCH="${TARGETARCH:-$(dpkg --print-architecture)}"; \
    curl -fsSL -o /tmp/kubectl "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl"; \
    curl -fsSL -o /tmp/kubectl.sha256 "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl.sha256"; \
    echo "$(cat /tmp/kubectl.sha256)  /tmp/kubectl" | sha256sum --check; \
    install -o root -g root -m 0755 /tmp/kubectl /usr/local/bin/kubectl; \
    rm -f /tmp/kubectl /tmp/kubectl.sha256; \
    kubectl version --client

# --- SCP CLI ---
RUN set -euo pipefail; \
    curl -fsSL -o /usr/local/bin/scp-cli https://docs.e.samsungsdscloud.com/tools/cli/linux/scp-cli; \
    chmod 0755 /usr/local/bin/scp-cli; \
    scp-cli --help

# Pre-generate bash completions and configure aliases
RUN set -euo pipefail; \
    kubectl completion bash > /etc/bash_completion.d/kubectl; \
    helm completion bash > /etc/bash_completion.d/helm; \
    printf '%s\n' \
      '' \
      '# Web-IDE bash completions & aliases' \
      'if [ -f /usr/share/bash-completion/bash_completion ]; then' \
      '  source /usr/share/bash-completion/bash_completion' \
      'fi' \
      'alias ll="ls -alF"' \
      'alias la="ls -A"' \
      'alias l="ls -CF"' \
      'alias cls="clear"' \
      'alias k="kubectl"' \
      'alias h="helm"' \
      'alias tf="terraform"' \
      'alias scp="scp-cli"' \
      'complete -o default -F __start_kubectl k' \
      'complete -C /usr/bin/terraform terraform tf' \
      >> /etc/bash.bashrc

# Install VS Code extensions for autocompletion
USER coder

RUN code-server --install-extension hashicorp.terraform && \
    code-server --install-extension ms-azuretools.vscode-docker && \
    code-server --install-extension vscjava.vscode-java-pack && \
    code-server --install-extension dbaeumer.vscode-eslint && \
    code-server --install-extension esbenp.prettier-vscode && \
    code-server --install-extension ms-kubernetes-tools.vscode-kubernetes-tools && \
    code-server --install-extension redhat.vscode-yaml

# Set default shell to bash
ENV SHELL=/bin/bash
