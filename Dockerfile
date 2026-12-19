# syntax=docker/dockerfile:1

# debian-tui (published as ghcr.io/mrleecha/debian-tui)
#
# Base: Debian 13 (trixie) slim + Node.js 26.
# Runtime: supervisord as PID 1 manages dropbear; root public-key SSH login;
# Herdr TUI, eza/bat, Helix Mono + Maple Mono NF CN system fonts.
#
# CI builds multi-arch (linux/amd64 + linux/arm64) images on GitHub Actions and
# publishes them to GHCR:
#   ghcr.io/mrleecha/debian-tui:latest

FROM debian:13-slim

ARG NODE_VERSION=26.15.1
ARG HERDR_VERSION=latest
ARG TARGETARCH

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    HOME=/root \
    SSH_PORT=22

# Requested packages plus fontconfig/unzip (needed for system fonts).
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       bash \
       ca-certificates \
       curl \
       wget \
       gettext \
       gh \
       git \
       jq \
       net-tools \
       lsof \
       eza \
       bat \
       dropbear \
       procps \
       python3 \
       ripgrep \
       supervisor \
       vim \
       fontconfig \
       unzip \
       libatomic1 \
    && rm -rf /var/lib/apt/lists/* \
    && rm -f /etc/ssh/ssh_host_* \
    && ln -sf /usr/bin/batcat /usr/local/bin/bat

# Node.js 26 official Linux binaries (x86_64 / arm64), checksum-verified.
RUN set -eu; \
    case "${TARGETARCH}" in \
      amd64) node_arch=x64; openssl_arch=linux-x86_64 ;; \
      arm64) node_arch=arm64; openssl_arch=linux-aarch64 ;; \
      *) echo "unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    node_file="node-v${NODE_VERSION}-linux-${node_arch}.tar.gz"; \
    cd /tmp; \
    curl -fsSL --retry 3 "https://nodejs.org/dist/v${NODE_VERSION}/${node_file}" -o "${node_file}"; \
    curl -fsSL --retry 3 "https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt" -o SHASUMS256.txt; \
    grep "  ${node_file}$" SHASUMS256.txt | sha256sum -c -; \
    tar -xzf "${node_file}" -C /usr/local --strip-components=1 --no-same-owner; \
    for d in /usr/local/include/node/openssl/archs/*; do \
      [ -d "$d" ] || continue; \
      [ "${d##*/}" = "${openssl_arch}" ] || rm -rf "$d"; \
    done; \
    rm -f "${node_file}" SHASUMS256.txt; \
    node --version; \
    npm --version

# Herdr TUI binary (checksum-verified, Linux x86_64 / aarch64).
RUN set -eu; \
    case "${TARGETARCH}" in \
      amd64) herdr_asset=linux-x86_64 ;; \
      arm64) herdr_asset=linux-aarch64 ;; \
      *) echo "unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    curl -fsSL --retry 3 https://herdr.dev/latest.json -o /tmp/herdr.json; \
    if [ "${HERDR_VERSION}" = "latest" ]; then \
      herdr_url="$(jq -r --arg a "${herdr_asset}" '.assets[$a] // empty' /tmp/herdr.json)"; \
      herdr_sha="$(jq -r --arg a "${herdr_asset}" '.sha256[$a] // empty' /tmp/herdr.json)"; \
      herdr_ver="$(jq -r '.version' /tmp/herdr.json)"; \
    else \
      herdr_url="$(jq -r --arg v "${HERDR_VERSION}" --arg a "${herdr_asset}" '.releases[$v].assets[$a] // empty' /tmp/herdr.json)"; \
      herdr_sha="$(jq -r --arg v "${HERDR_VERSION}" --arg a "${herdr_asset}" '.releases[$v].sha256[$a] // empty' /tmp/herdr.json)"; \
      herdr_ver="${HERDR_VERSION}"; \
    fi; \
    test -n "${herdr_url}" && test -n "${herdr_sha}" && test "${herdr_sha}" != "null"; \
    curl -fsSL --retry 3 "${herdr_url}" -o /tmp/herdr; \
    echo "${herdr_sha}  /tmp/herdr" | sha256sum -c -; \
    install -m 0755 /tmp/herdr /usr/local/bin/herdr; \
    test "$(/usr/local/bin/herdr --version | awk '{print $NF}')" = "${herdr_ver}"; \
    rm -f /tmp/herdr /tmp/herdr.json

# System fonts: Helix Mono (preferred monospace) and Maple Mono NF CN (fallback).
RUN set -eu; \
    curl -fsSL --retry 3 "https://github.com/HelixDB/helix-mono/releases/download/v1.0/HelixMono-1.0.zip" -o /tmp/helix-mono.zip; \
    echo "f163b110b1d9fd87fcf5fed69fd20491b8b46170bffd93d4e1db0df5548fdb80  /tmp/helix-mono.zip" | sha256sum -c -; \
    curl -fsSL --retry 3 "https://github.com/subframe7536/maple-font/releases/download/v7.9/MapleMono-NF-CN.zip" -o /tmp/maple-mono.zip; \
    echo "af913b6322905348b3f50e4397fedc35b3a880db5effcce7969003051dcd3e94  /tmp/maple-mono.zip" | sha256sum -c -; \
    rm -rf /tmp/helix-mono /tmp/maple-mono; \
    mkdir -p /tmp/helix-mono /tmp/maple-mono; \
    unzip -q /tmp/helix-mono.zip -d /tmp/helix-mono; \
    unzip -q /tmp/maple-mono.zip -d /tmp/maple-mono; \
    install -d /usr/share/fonts/truetype/helix-mono /usr/share/fonts/truetype/maple-mono-nf-cn; \
    install -m 0644 \
      /tmp/helix-mono/HelixMono/ttf/HelixMono-Regular.ttf \
      /tmp/helix-mono/HelixMono/ttf/HelixMono-Bold.ttf \
      /tmp/helix-mono/HelixMono/ttf/HelixMono-Italic.ttf \
      /tmp/helix-mono/HelixMono/ttf/HelixMono-BoldItalic.ttf \
      /usr/share/fonts/truetype/helix-mono/; \
    install -m 0644 \
      /tmp/maple-mono/MapleMono-NF-CN-Regular.ttf \
      /tmp/maple-mono/MapleMono-NF-CN-Bold.ttf \
      /tmp/maple-mono/MapleMono-NF-CN-Italic.ttf \
      /tmp/maple-mono/MapleMono-NF-CN-BoldItalic.ttf \
      /usr/share/fonts/truetype/maple-mono-nf-cn/; \
    install -m 0644 /tmp/helix-mono/HelixMono/OFL.txt /usr/share/doc/fonts-helix-mono-OFL.txt; \
    install -m 0644 /tmp/maple-mono/LICENSE.txt /usr/share/doc/fonts-maple-mono-nf-cn-LICENSE.txt; \
    fc-cache -f >/dev/null; \
    rm -rf /tmp/helix-mono /tmp/maple-mono /tmp/helix-mono.zip /tmp/maple-mono.zip

COPY --chmod=0644 fonts.conf /etc/fonts/conf.d/99-tui-fonts.conf
COPY --chmod=0644 vimrc.local /etc/vim/vimrc.local
COPY --chmod=0644 supervisord.conf /etc/supervisord.conf
COPY --chmod=0755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

# Build-time seed for the /root bind mount (copied by entrypoint on first start).
RUN set -eu; \
    mkdir -p /opt/home-seed /workspace; \
    cp -a /etc/skel/. /opt/home-seed/; \
    install -m 0644 /etc/vim/vimrc.local /opt/home-seed/.vimrc; \
    printf '%s\n' \
      '# ~/.profile: executed by the command interpreter for login shells.' \
      'if [ -n "$BASH_VERSION" ]; then' \
      '    if [ -f "$HOME/.bashrc" ]; then' \
      '        . "$HOME/.bashrc"' \
      '    fi' \
      'fi' \
      '' \
      '# ~/.local/bin is added by /etc/profile.d/10-tui-path.sh (login shells)' \
      '# and /etc/bash.bashrc (interactive shells) when it exists.' \
      'if [ -d "$HOME/bin" ] ; then' \
      '    PATH="$HOME/bin:$PATH"' \
      'fi' \
      > /opt/home-seed/.profile; \
    printf '%s\n' \
      '' \
      '# --- debian-tui aliases (override Debian default ls alias) ---' \
      "alias ls='eza -g --icons --git --group-directories-first'" \
      "alias ll='eza -glh --icons --git --group-directories-first'" \
      "alias l='eza -glah --icons --git --group-directories-first'" \
      "alias lt='eza --tree --level=2 --icons'" \
      "alias cat='bat -pp'" \
      >> /opt/home-seed/.bashrc; \
    chmod 0755 /workspace

# Shell conveniences: eza/bat aliases, ~/.local/bin on PATH, /workspace login cwd.
RUN cat >> /etc/bash.bashrc <<'EOF'

# --- debian-tui ---
if [ -d "$HOME/.local/bin" ]; then
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
  esac
fi

alias ls='eza -g --icons --git --group-directories-first'
alias ll='eza -glh --icons --git --group-directories-first'
alias l='eza -glah --icons --git --group-directories-first'
alias lt='eza --tree --level=2 --icons'
alias cat='bat -pp'

# Interactive SSH login starts in /workspace.
case $- in
  *i*)
    [ -d /workspace ] && cd /workspace
    ;;
esac
EOF

RUN cat > /etc/profile.d/10-tui-path.sh <<'EOF'
if [ -d "$HOME/.local/bin" ]; then
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
  esac
fi
EOF

# Build-time sanity checks.
RUN set -eu; \
    test "$(node --version | cut -d. -f1)" = "v26"; \
    npm --version >/dev/null; \
    herdr --version >/dev/null; \
    eza --version >/dev/null; \
    bat --version >/dev/null; \
    vim --version >/dev/null; \
    test -x /usr/sbin/dropbear; \
    test -x /usr/bin/dropbearkey; \
    ! dpkg -s systemd >/dev/null 2>&1; \
    test ! -e /usr/bin/systemctl; \
    fc-match monospace | grep -qi 'Helix Mono'; \
    fc-list | grep -qi 'Maple Mono NF CN'

WORKDIR /workspace
VOLUME ["/workspace"]
EXPOSE 22

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisord.conf"]
