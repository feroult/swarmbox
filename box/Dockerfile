# SwarmBox 2.0 image. Slim: no agent; addons arrive on demand, and other programs come from stacks and packages (Nix).
# Layer order: stable first (packages, Podman, pinned downloads), volatile last (scripts, configuration).
ARG NODE_VERSION=24
FROM node:${NODE_VERSION}-trixie-slim
ARG DEBIAN_FRONTEND=noninteractive

# System packages (Debian 13 "trixie" base). Every RUN that downloads cleans up in the same RUN.
RUN apt-get update && apt-get install -y \
    git \
    curl \
    wget \
    python3 \
    python3-pip \
    python3-venv \
    build-essential \
    unzip \
    sudo \
    vim \
    nano \
    procps \
    net-tools \
    netcat-openbsd \
    iputils-ping \
    bind9-dnsutils \
    htop \
    tree \
    jq \
    zip \
    tar \
    gzip \
    bzip2 \
    xz-utils \
    ca-certificates \
    openssh-client \
    rsync \
    file \
    less \
    man-db \
    bash-completion \
    sqlite3 \
    && rm -rf /var/lib/apt/lists/*

# Nested rootless Podman: no host socket is ever mounted.
# netavark + aardvark-dns give nested networks DNS by container name (netavark needs iptables for its firewall
# driver, which Debian only lists as a hidden requirement); uidmap provides newuidmap/newgidmap; libcap2-bin setcap.
RUN apt-get update && \
    apt-get install -y podman netavark aardvark-dns iptables uidmap libcap2-bin && \
    # Podman only recommends criu (checkpoint and restore, unused here); criu drags in python3-protobuf, which the
    # release scan flags (GHSA-8qvm-5x2c-j2w7, GHSA-7gcm-g887-7qv7). Removing it does not remove podman.
    apt-get purge -y criu python3-pycriu python3-protobuf && \
    rm -rf /var/lib/apt/lists/*

# The NVIDIA Container Toolkit's two programs, for the host's GPU in the nested containers (docs/gpu.md): nvidia-ctk writes the CDI
# spec of the box at every start and nvidia-cdi-hook is what that spec runs for each nested container. Only these two files of the
# release's nvidia-container-toolkit-base package (no postinst, no systemd units), pinned by the SHA-256 of the release archive.
ARG NVIDIA_CTK_VERSION=1.20.2
ARG NVIDIA_CTK_SHA256_AMD64=8faf7f3abbd13606d7a8519cec00f49fba407e136328850453ac1f0f94a0652f
ARG NVIDIA_CTK_SHA256_ARM64=7c8cd2d655ce5470377f655640207eb257cba05068177133a17763106b2b9fac
RUN case "$(dpkg --print-architecture)" in \
        amd64) A=amd64; SHA256=$NVIDIA_CTK_SHA256_AMD64 ;; \
        arm64) A=arm64; SHA256=$NVIDIA_CTK_SHA256_ARM64 ;; \
        *) echo "nvidia-ctk: unsupported architecture $(dpkg --print-architecture)" >&2; exit 1 ;; \
    esac && \
    T="nvidia-container-toolkit_${NVIDIA_CTK_VERSION}_deb_$A.tar.gz" && \
    mkdir /tmp/nct && cd /tmp/nct && \
    curl -fsSL -o "$T" "https://github.com/NVIDIA/nvidia-container-toolkit/releases/download/v${NVIDIA_CTK_VERSION}/$T" && \
    echo "$SHA256  $T" | sha256sum -c - && \
    tar -xzf "$T" --wildcards --no-anchored "nvidia-container-toolkit-base_${NVIDIA_CTK_VERSION}-1_$A.deb" && \
    dpkg-deb -x "$(find . -name "nvidia-container-toolkit-base_*.deb")" root && \
    install -m 755 root/usr/bin/nvidia-ctk root/usr/bin/nvidia-cdi-hook /usr/bin/ && \
    cd / && rm -rf /tmp/nct && nvidia-ctk --version

# Chromium, for the chrome-devtools MCP. chromium-l10n: without it Chromium's own locale (Intl) is en-US whatever the person's language;
# its *.pak.info files (68 MB) are build metadata that Chromium never reads
RUN apt-get update && \
    apt-get install -y chromium chromium-l10n && \
    rm -f /usr/lib/chromium/locales/*.pak.info && \
    rm -rf /var/lib/apt/lists/*

# The fixed user. The base image already has user and group "node" with UID and GID 1000:
# rename it instead of adding a second user. sudo without a password is intentional: the box is the sandbox.
RUN usermod -l agent node && \
    groupmod -n agent node && \
    usermod -d /home/agent -m agent && \
    usermod -s /bin/bash agent && \
    echo "agent ALL=(ALL) NOPASSWD: ALL" >> /etc/sudoers

# --- Nested rootless Podman settings (the reason for each is under "Nested Podman and its isolation cost" in docs/design.md) ---
# 1. File capabilities instead of the setuid bit: a setuid-root binary does not work in an unprivileged container.
RUN chmod u-s /usr/bin/newuidmap /usr/bin/newgidmap && \
    setcap cap_setuid+ep /usr/bin/newuidmap && \
    setcap cap_setgid+ep /usr/bin/newgidmap
# 2. subuid/subgid: the rename above leaves a stale range for "node"; 1001..65535 works with keep-id and without.
RUN echo "agent:1001:64535" > /etc/subuid && \
    echo "agent:1001:64535" > /etc/subgid
# 3. System-wide defaults (the home is a bind mount, so nothing here can live under it): native overlay with
#    ignore_chown_errors (only ~64k user IDs), utsns=host (the nested crun cannot sethostname), no systemd
#    (cgroupfs, file events), netavark for DNS between nested containers.
RUN mkdir -p /etc/containers && \
    printf '[storage]\ndriver = "overlay"\n\n[storage.options.overlay]\nignore_chown_errors = "true"\n' > /etc/containers/storage.conf && \
    printf '[containers]\nutsns = "host"\n[engine]\ncgroup_manager = "cgroupfs"\nevents_logger = "file"\n[network]\nnetwork_backend = "netavark"\n' > /etc/containers/containers.conf

# npm cache outside the home, owned by agent (created with the right owner, no chown -R afterwards). An npm run as
# root leaves root-owned entries that make a later npm as agent fail with EACCES (an `npm cache clean` leaves root-owned
# _logs and a stamp file behind: found by the image test), so the install below uses its own cache in /tmp and removes it.
ENV NPM_CONFIG_CACHE=/opt/npm-cache
RUN install -d -o agent -g agent -m 755 /opt/npm-cache

# Pinned chrome-devtools-mcp: the registry runs the installed program, never npx.
ARG CHROME_DEVTOOLS_MCP_VERSION=1.12.0
RUN npm install -g --cache /tmp/npm-build-cache chrome-devtools-mcp@${CHROME_DEVTOOLS_MCP_VERSION} && chrome-devtools-mcp --version && rm -rf /tmp/npm-build-cache

# uv (fast Python package manager), system-wide, at a pinned version. Upstream publishes a SHA-256 for each release archive
# (uv-<target>.tar.gz.sha256 beside it) but none for its install script, so the archive is fetched directly and checked against
# the values below (copied from those files), the way herdr-core is; uv and uvx are the only two programs in it.
ARG UV_VERSION=0.9.5
ARG UV_SHA256_AMD64=2cf10babba653310606f8b49876cfb679928669e7ddaa1fb41fb00ce73e64f66
ARG UV_SHA256_ARM64=9db0c2f6683099f86bfeea47f4134e915f382512278de95b2a0e625957594ff3
RUN case "$(dpkg --print-architecture)" in \
        amd64) D=uv-x86_64-unknown-linux-gnu; SHA256=$UV_SHA256_AMD64 ;; \
        arm64) D=uv-aarch64-unknown-linux-gnu; SHA256=$UV_SHA256_ARM64 ;; \
        *) echo "uv: unsupported architecture $(dpkg --print-architecture)" >&2; exit 1 ;; \
    esac && \
    curl -fsSL --retry 3 -o "/tmp/$D.tar.gz" "https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/$D.tar.gz" && \
    echo "$SHA256  /tmp/$D.tar.gz" | sha256sum -c - && \
    tar -xzf "/tmp/$D.tar.gz" -C /usr/local/bin --strip-components=1 "$D/uv" "$D/uvx" && \
    chmod 755 /usr/local/bin/uv /usr/local/bin/uvx && \
    rm -f "/tmp/$D.tar.gz" && uv --version

# Environment
ENV LANG=C.UTF-8
ENV BROWSER=/usr/local/bin/swarmbox-open
ENV CHROME_BIN=/usr/bin/chromium
ENV PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true
ENV PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium

# Starship prompt: a pinned release with its published SHA-256 verified (static musl binaries)
ARG STARSHIP_VERSION=1.27.0
RUN case "$(dpkg --print-architecture)" in \
        amd64) T=starship-x86_64-unknown-linux-musl.tar.gz ;; \
        arm64) T=starship-aarch64-unknown-linux-musl.tar.gz ;; \
        *) echo "starship: unsupported architecture $(dpkg --print-architecture)" >&2; exit 1 ;; \
    esac && \
    BASE="https://github.com/starship/starship/releases/download/v${STARSHIP_VERSION}" && \
    cd /tmp && curl -fsSL -O "$BASE/$T" && curl -fsSL -O "$BASE/$T.sha256" && \
    echo "$(tr -d '[:space:]' < "$T.sha256")  $T" | sha256sum -c - && \
    tar -xzf "$T" -C /usr/local/bin starship && chmod 755 /usr/local/bin/starship && \
    rm -f "/tmp/$T" "/tmp/$T.sha256"

# The multiplexer: herdr-core (hc daemon, OpenRPC + OSC 7501), pinned by SHA-256.
ARG HERDR_CORE_VERSION=0.1.21
ARG HERDR_CORE_SHA256_AMD64=78424755c10a40dde38a0bdb55c20ac19706e9ae05ed68fc2acf1fcff0d941c1
ARG HERDR_CORE_SHA256_ARM64=e844a2bfab48a226097679d076bc83042fe57fccef5387ef802e5b24e78b529a
RUN case "$(dpkg --print-architecture)" in \
        amd64) T=herdr-core-linux-x86_64.tar.gz; SHA256=$HERDR_CORE_SHA256_AMD64 ;; \
        arm64) T=herdr-core-linux-aarch64.tar.gz; SHA256=$HERDR_CORE_SHA256_ARM64 ;; \
        *) echo "herdr-core: unsupported architecture $(dpkg --print-architecture)" >&2; exit 1 ;; \
    esac && \
    curl -fsSL -o "/tmp/$T" "https://releases.herdr.dev/core/${HERDR_CORE_VERSION}/$T" && \
    echo "$SHA256  /tmp/$T" | sha256sum -c - && \
    tar -xzf "/tmp/$T" -C /usr/local/bin herdr-core && \
    chmod 755 /usr/local/bin/herdr-core && \
    ln -sf /usr/local/bin/herdr-core /usr/local/bin/hc && \
    rm -f "/tmp/$T" && hc --version

# Dependencies for the herdr web gateway (ws + local xterm.js & symbol font bundles, zero runtime CDN calls).
COPY container/web/herdr/package.json /usr/local/share/swarmbox/herdr-web/package.json
RUN cd /usr/local/share/swarmbox/herdr-web && \
    npm install --omit=dev --no-audit --no-fund --cache /tmp/npm-build-cache && \
    rm -rf /tmp/npm-build-cache

# Full upstream JetBrains Mono WOFF2 webfonts (OFL-1.1, pinned by SHA-256) with complete box-drawing,
# block-element, geometric-shape, arrow, and Powerline glyph coverage (no Google Fonts subsetting).
ARG JETBRAINS_MONO_VERSION=2.304
ARG JETBRAINS_MONO_SHA256=6f6376c6ed2960ea8a963cd7387ec9d76e3f629125bc33d1fdcd7eb7012f7bbf
RUN curl -fsSL -o /tmp/JetBrainsMono.zip \
        "https://github.com/JetBrains/JetBrainsMono/releases/download/v${JETBRAINS_MONO_VERSION}/JetBrainsMono-${JETBRAINS_MONO_VERSION}.zip" && \
    echo "${JETBRAINS_MONO_SHA256}  /tmp/JetBrainsMono.zip" | sha256sum -c - && \
    mkdir -p /usr/local/share/swarmbox/herdr-web/fonts && \
    unzip -q -j /tmp/JetBrainsMono.zip \
        fonts/webfonts/JetBrainsMono-Regular.woff2 \
        fonts/webfonts/JetBrainsMono-SemiBold.woff2 \
        fonts/webfonts/JetBrainsMono-Bold.woff2 \
        fonts/webfonts/JetBrainsMono-Italic.woff2 \
        -d /usr/local/share/swarmbox/herdr-web/fonts && \
    rm -f /tmp/JetBrainsMono.zip

# Mermaid (MIT), for the diagrams of the File Viewer's Markdown: only its self-contained browser bundle from the npm
# tarball (pinned by SHA-256), not the package and its ~200 MB of dependencies. Served at /vendor/mermaid.js.
ARG MERMAID_VERSION=12.3.0
ARG MERMAID_SHA256=be0684e8d20bfc874df12c0f04927a5c482f57f2200eec54cca52a4583fd4040
RUN curl -fsSL -o /tmp/mermaid.tgz "https://registry.npmjs.org/mermaid/-/mermaid-${MERMAID_VERSION}.tgz" && \
    echo "${MERMAID_SHA256}  /tmp/mermaid.tgz" | sha256sum -c - && \
    mkdir -p /usr/local/share/swarmbox/herdr-web/vendor && \
    tar -xzf /tmp/mermaid.tgz -C /usr/local/share/swarmbox/herdr-web/vendor --strip-components=2 package/dist/mermaid.min.js && \
    test -s /usr/local/share/swarmbox/herdr-web/vendor/mermaid.min.js && \
    rm -f /tmp/mermaid.tgz

# Python virtual environment at /opt/flow (the "(swarmbox)" prompt); the directory is created with agent as owner (no chown -R)
RUN install -d -o agent -g agent -m 755 /opt/flow
USER agent
RUN python3 -m venv --prompt swarmbox /opt/flow && /opt/flow/bin/pip install --no-cache-dir --upgrade pip
USER root

# Stacks (docs/stacks-design.md): /nix is the mount point of the volume <name>-nix. Owned by agent, so a new volume starts
# with that owner; Nix itself is installed into the volume on first use by `swarmbox-stack setup`, not here.
RUN install -d -o agent -g agent -m 755 /nix && install -d -m 755 /etc/nix

# --- Volatile layers: scripts, configuration, the web server ---
COPY container/config/starship.toml /etc/swarmbox/starship.toml
COPY container/config/bashrc.sh /etc/swarmbox/bashrc.sh
COPY container/config/ssh-swarmbox.conf /etc/ssh/ssh_config.d/swarmbox.conf
COPY container/config/nix.conf /etc/nix/nix.conf
COPY container/core/ /usr/local/share/swarmbox/core/
COPY container/api/ /usr/local/share/swarmbox/api/
COPY container/bots/ /usr/local/share/swarmbox/bots/
COPY container/t3/ /usr/local/share/swarmbox/t3/
COPY container/web/herdr/*.mjs /usr/local/share/swarmbox/herdr-web/
COPY container/web/herdr/chat/ /usr/local/share/swarmbox/herdr-web/chat/
COPY container/web/herdr/public/ /usr/local/share/swarmbox/herdr-web/public/
# One HTTP request per page script: esbuild (a devDependency) bundles /app.js and /viewer.js into public/dist/, which the
# server prefers over the modular source. Installed, run and pruned in this one layer, so esbuild is not in the image.
# Pre-compressed .br and .gz sidecars are generated for immutable compressible assets so serveFile streams them with zero
# runtime compression CPU/RAM.
RUN cd /usr/local/share/swarmbox/herdr-web && \
    export NPM_CONFIG_CACHE=/tmp/npm-build-cache && \
    npm install --include=dev --no-audit --no-fund && \
    npm run build && \
    test -s public/dist/app.js && test -s public/dist/viewer.js && \
    npm prune --omit=dev --no-audit --no-fund && \
    rm -rf /tmp/npm-build-cache && \
    node --input-type=module -e 'import fs from "node:fs"; import zlib from "node:zlib"; \
      for (const f of process.argv.slice(1)) { \
        const b = fs.readFileSync(f); \
        fs.writeFileSync(f + ".br", zlib.brotliCompressSync(b, { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 9, [zlib.constants.BROTLI_PARAM_SIZE_HINT]: b.length } })); \
        fs.writeFileSync(f + ".gz", zlib.gzipSync(b, { level: 9 })); \
      }' \
      public/dist/*.js public/app.css public/conn-card.css public/viewer.css public/index.html public/usage.html public/previews.html \
      vendor/mermaid.min.js \
      node_modules/@xterm/xterm/lib/xterm.js \
      node_modules/@xterm/xterm/css/xterm.css \
      node_modules/@xterm/addon-fit/lib/addon-fit.js \
      node_modules/@xterm/addon-web-links/lib/addon-web-links.js \
      node_modules/@xterm/addon-canvas/lib/addon-canvas.js \
      node_modules/@xterm/addon-unicode11/lib/addon-unicode11.js
COPY container/scripts/dirs.sh /usr/local/lib/swarmbox/dirs.sh
COPY container/scripts/mux/ /usr/local/lib/swarmbox/mux/
COPY container/scripts/starship-init.sh /etc/swarmbox/scripts/starship-init.sh
COPY container/scripts/messages.sh /etc/swarmbox/scripts/messages.sh
COPY container/scripts/swarmbox-statusline.sh /usr/local/bin/swarmbox-statusline
COPY container/scripts/ssh-key.sh /usr/local/bin/swarmbox-pubkey
COPY container/mcp/ /etc/swarmbox/mcp/
COPY container/scripts/swarmbox-attach.sh /usr/local/bin/swarmbox-attach
COPY container/scripts/swarmbox-open.py /usr/local/bin/swarmbox-open
# Previews: a port of the box shared through the web port by its own name (3030.localhost, 3030.<domain>, <name>.<domain>).
COPY container/scripts/swarmbox-preview.py /usr/local/bin/swarmbox-preview
# Usage: the tokens and estimated cost of the agents per worktree, read from their transcripts (Settings > Usage reads its JSON).
COPY container/scripts/swarmbox-usage.py /usr/local/bin/swarmbox-usage
# Containers: what the nested Podman holds and freeing its space (Settings > Containers reads its JSON).
COPY container/scripts/swarmbox-podman.py /usr/local/bin/swarmbox-podman
# Storage: fast disk usage summary and safe cleanups (Settings > Storage reads its JSON; docs/storage.md).
COPY container/scripts/swarmbox-disk.py /usr/local/bin/swarmbox-disk
# What every agent session is told about showing the user a file or a server (swarmbox_agents.py _sb_with_notes).
COPY container/config/agent-notes.md /usr/local/share/swarmbox/agent-notes.md
COPY container/scripts/swarmbox-web.sh /usr/local/bin/swarmbox-web
COPY container/scripts/swarmbox-addon.sh /usr/local/bin/swarmbox-addon
COPY container/scripts/swarmbox-bus.py /usr/local/bin/swarmbox-bus
# Socket activation of the nested Podman service: started at the first connection, gone when idle (entrypoint step 8).
COPY container/scripts/swarmbox-sockact.py /usr/local/bin/swarmbox-sockact
# An MCP server of the registry with "lazy": true starts at its first tool call, not with every agent session (swarmbox-mcp).
COPY container/scripts/swarmbox-mcp-lazy.py /usr/local/bin/swarmbox-mcp-lazy
# The shared headless Chromium (docs/browser.md): started at its first use, stopped when idle; `swarmbox-browser mode shared`.
COPY container/scripts/swarmbox-browser.py /usr/local/bin/swarmbox-browser
# The tabs of the box (list, active, screen, send): a capability of the host with its own command, separate from the bus.
COPY container/scripts/swarmbox-tabs.py /usr/local/bin/swarmbox-tabs
COPY container/scripts/swarmbox_tabs_base.py container/scripts/swarmbox_chats.py /usr/local/lib/swarmbox/
# The engine of the Chat: the conversations whose agents run in program mode (docs/chat-mode.md).
COPY container/scripts/swarmbox-chat.sh /usr/local/bin/swarmbox-chat
# The core of the box (box-v1, docs/core.md) and its bots (bots-v1, docs/bots.md), for every client, and the bridge of T3 Code (docs/t3.md): one launcher under
# three names.
COPY container/scripts/swarmbox-block.sh /usr/local/bin/swarmbox-core
COPY container/scripts/swarmbox-block.sh /usr/local/bin/swarmbox-bots
COPY container/scripts/swarmbox-block.sh /usr/local/bin/swarmbox-t3
# The core for a program in Python.
COPY container/scripts/swarmbox_core.py /usr/local/lib/swarmbox/swarmbox_core.py
# Restart, reset or rebuild the box from inside it, through the host's warden (docs/warden-design.md).
COPY container/scripts/swarmbox-box.py /usr/local/bin/swarmbox-box
COPY container/scripts/swarmbox-worktree.py /usr/local/bin/swarmbox-worktree
# The pass / warn / fail report of the box (`swarmbox doctor` on the host runs it after its own checks).
COPY container/scripts/swarmbox-doctor.py /usr/local/bin/swarmbox-doctor
COPY container/scripts/swarmbox-state.py /usr/local/bin/swarmbox-state
# The command of the box, `swarmbox GROUP ACTION` (docs/commands.md): a client of the APIs of the box.
COPY container/cli/swarmbox.py /usr/local/bin/swarmbox
COPY container/cli/swarmbox_cli/ /usr/local/lib/swarmbox/cli/swarmbox_cli/
COPY container/scripts/swarmbox-agents.py /usr/local/bin/swarmbox-agents
COPY container/scripts/swarmbox_settings.py /usr/local/lib/swarmbox/swarmbox_settings.py
COPY container/scripts/swarmbox_agents.py /usr/local/lib/swarmbox/swarmbox_agents.py
COPY container/scripts/swarmbox-agent-auth.py /usr/local/bin/swarmbox-agent-auth
COPY container/scripts/swarmbox_agent_auth.py /usr/local/lib/swarmbox/swarmbox_agent_auth.py
COPY container/scripts/swarmbox-shim.sh /usr/local/bin/swarmbox-shim
# The host's GPU in the box and its nested containers (docs/gpu.md): serve runs `swarmbox-gpu setup` at step 6d.
COPY container/scripts/swarmbox-gpu.sh /usr/local/bin/swarmbox-gpu
# The GPU code the addons share (NVML, the driver's libraries, a pinned CUDA build from Nix): a few KB of Python, the builds are not here.
COPY container/scripts/swarmbox_gpu.py /usr/local/lib/swarmbox/swarmbox_gpu.py
# Stacks: the command, the hook that agents' commands load (BASH_ENV), the pins and the recipes.
COPY container/scripts/swarmbox-stack.py /usr/local/bin/swarmbox-stack
COPY container/config/stack-env.sh /usr/local/lib/swarmbox/stack-env.sh
COPY container/stack/ /usr/local/lib/swarmbox/stack/
COPY container/addons/ /usr/local/lib/swarmbox/addons/
# The box's MCP servers (docs/mcp.md): the registry, secrets, OAuth, the HTTP bridge and the list each agent gets.
COPY container/scripts/swarmbox-mcp.py /usr/local/bin/swarmbox-mcp
COPY container/scripts/swarmbox_mcp.py container/scripts/swarmbox_mcp_remote.py /usr/local/lib/swarmbox/
# The addon manifests are read-only data of the image; `swarmbox-addon link --system` below generates the shims,
# the index and addon-ports from them. No agent is installed here: the first call of a shim installs it.
COPY container/scripts/swarmbox-install.sh /usr/local/bin/swarmbox-install
# The helper archive: what `swarmbox-entrypoint host-helper` writes. container/host/ holds swarmbox-host (the `swarmbox` command,
# which `swarmbox-install` prints an installer for), VERSION and DEFAULTS; addon-ports is written by `swarmbox-addon link --system` below, always, empty
# when no manifest has ports.
COPY container/host/ /usr/local/share/swarmbox/host/
COPY cloudflare-setup.py /usr/local/share/swarmbox/host/cloudflare-setup.py
COPY container/entrypoint.sh /usr/local/bin/swarmbox-entrypoint
RUN chmod 644 /etc/swarmbox/starship.toml /etc/swarmbox/bashrc.sh /etc/ssh/ssh_config.d/swarmbox.conf /etc/nix/nix.conf /usr/local/lib/swarmbox/stack-env.sh \
        /usr/local/lib/swarmbox/dirs.sh /usr/local/lib/swarmbox/swarmbox_settings.py /usr/local/lib/swarmbox/swarmbox_agents.py /usr/local/lib/swarmbox/swarmbox_core.py /usr/local/lib/swarmbox/swarmbox_tabs_base.py /usr/local/lib/swarmbox/swarmbox_chats.py /usr/local/lib/swarmbox/swarmbox_agent_auth.py /usr/local/lib/swarmbox/swarmbox_gpu.py /usr/local/lib/swarmbox/swarmbox_mcp.py /usr/local/lib/swarmbox/swarmbox_mcp_remote.py /etc/swarmbox/scripts/starship-init.sh /etc/swarmbox/scripts/messages.sh && \
    chmod 755 /usr/local/bin/swarmbox-statusline /usr/local/bin/swarmbox-pubkey \
        /usr/local/bin/swarmbox-attach /usr/local/bin/swarmbox-open /usr/local/bin/swarmbox-preview /usr/local/bin/swarmbox-usage /usr/local/bin/swarmbox-podman /usr/local/bin/swarmbox-disk /usr/local/bin/swarmbox-web /usr/local/bin/swarmbox-addon /usr/local/bin/swarmbox-bus /usr/local/bin/swarmbox-sockact /usr/local/bin/swarmbox-mcp-lazy /usr/local/bin/swarmbox-browser /usr/local/bin/swarmbox-tabs /usr/local/bin/swarmbox-chat /usr/local/bin/swarmbox-core /usr/local/bin/swarmbox-bots /usr/local/bin/swarmbox-t3 /usr/local/bin/swarmbox-box /usr/local/bin/swarmbox-worktree /usr/local/bin/swarmbox-doctor /usr/local/bin/swarmbox-state /usr/local/bin/swarmbox /usr/local/bin/swarmbox-agents /usr/local/bin/swarmbox-agent-auth /usr/local/bin/swarmbox-shim /usr/local/bin/swarmbox-gpu /usr/local/bin/swarmbox-stack /usr/local/bin/swarmbox-mcp /usr/local/bin/swarmbox-install /usr/local/bin/swarmbox-entrypoint && \
    ln -sf /usr/local/bin/swarmbox-open /usr/local/bin/xdg-open && \
    chmod 755 /usr/local/share/swarmbox/host/swarmbox-host /usr/local/share/swarmbox/herdr-web/server.mjs /usr/local/share/swarmbox/herdr-web/cockpit.mjs && \
    chmod 644 /usr/local/share/swarmbox/agent-notes.md /usr/local/share/swarmbox/host/cloudflare-setup.py /usr/local/share/swarmbox/host/VERSION /usr/local/share/swarmbox/host/DEFAULTS && \
    chmod -R a+rX /usr/local/share/swarmbox/host /usr/local/share/swarmbox/core /usr/local/share/swarmbox/bots /usr/local/share/swarmbox/t3 /usr/local/share/swarmbox/api /usr/local/share/swarmbox/herdr-web && \
    chmod -R a+rX /etc/swarmbox/mcp /usr/local/lib/swarmbox/cli /usr/local/lib/swarmbox/addons /usr/local/lib/swarmbox/mux /usr/local/lib/swarmbox/stack && \
    find /usr/local/lib/swarmbox/addons -name '*.sh' -exec chmod 755 {} + && \
    swarmbox-addon link --system

# Build-time preinstall: WITH_ADDONS is a comma list of addon names (default empty: no addon is baked). Each one is
# installed by the same installer that an on-demand install runs, as agent (the owner of /opt/swarmbox/addons, so no chown -R and no
# root-owned entries; the npm cache rule: NPM_CONFIG_CACHE is /opt/npm-cache, owned by agent), into /opt/swarmbox/addons instead
# of the workspace. The fingerprint is recorded at that moment. An unknown name or a failed installer fails the build; with an
# empty list the loop does nothing. The core never names an addon: the names come from the argument and the manifests.
ARG WITH_ADDONS=""
RUN install -d -o agent -g agent -m 755 /opt/swarmbox /opt/swarmbox/addons
USER agent
RUN set -eu; set -f; \
    for t in $(printf '%s' "$WITH_ADDONS" | tr ',' ' '); do \
        swarmbox-addon install "$t" --image; \
    done
USER root

# The shell fragment runs from Debian's /etc/bash.bashrc leaves at once in a
# non-interactive shell, so the line below runs for interactive shells only; swarmbox-attach sources the fragment
# directly for a command run without a terminal.
RUN printf '\n# SwarmBox shell fragment\n[ -r /etc/swarmbox/bashrc.sh ] && . /etc/swarmbox/bashrc.sh\n' >> /etc/bash.bashrc

# The image-level shims are on the PATH of every process of the box, also outside a shell; the shell fragment puts the
# user-level shims before them.
ENV PATH=/usr/local/lib/swarmbox/shims:$PATH

# The commit the image was built from, for the Web Studio's About (the builds pass `git rev-parse HEAD`); last, so a new commit
# rebuilds only this layer. Empty when the build names none; the gateway then shows no commit.
ARG SWARMBOX_COMMIT=""
RUN printf '%s\n' "$SWARMBOX_COMMIT" > /usr/local/share/swarmbox/COMMIT && chmod 644 /usr/local/share/swarmbox/COMMIT

USER agent
WORKDIR /home/agent
ENTRYPOINT ["/usr/local/bin/swarmbox-entrypoint"]
CMD ["serve"]
