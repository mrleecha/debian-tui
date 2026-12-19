# debian-tui

基于 `debian:13-slim` 的 TUI 日常使用镜像，内置 **Herdr TUI**、Node.js 26、
OpenSSH、`eza`/`bat`、`gh`、`ffmpeg` 等工具，以及系统级字体
**Helix Mono**（首选）和 **Maple Mono NF CN**（次选/CJK fallback）。

镜像由 **GitHub Actions** 构建并发布到 GitHub Container Registry（GHCR），同时支持
`linux/amd64` 与 `linux/arm64`：

```text
ghcr.io/mrleecha/debian-tui:latest
```

## 镜像内容

- Base：`debian:13-slim`（Debian 13 trixie）
- **Node.js 26**：官方 Linux 二进制（x64/arm64，`v26.15.1`，SHA256 校验）
- 系统包：`bash`、`ca-certificates`、`curl`、`wget`、`gettext`、`ffmpeg`、`gh`、
  `git`、`jq`、`net-tools`、`lsof`、`eza`、`bat`、`openssh-server`、`procps`、
  `python3`、`ripgrep`、`supervisor`、`vim`；另外安装 `fontconfig`、`unzip`
  用于安装系统字体（Debian 的 `bat` 二进制名为 `batcat`，已建立
  `/usr/local/bin/bat` 软链）
- **Herdr TUI**：latest（SHA256 校验，x86_64/aarch64 静态二进制）
- **系统字体**（安装到 `/usr/share/fonts/truetype/`，不在 `$HOME` 下）：
  - `Helix Mono`（首选 monospace 字体）
  - `Maple Mono NF CN`（次选/中文 fallback）
  - fontconfig 优先级写入 `/etc/fonts/conf.d/99-tui-fonts.conf`
- **vim**：`/etc/vim/vimrc.local` 与首次生成的 `~/.vimrc` 均为
  `syntax on`、`set mouse-=a`
- **shell 配置**（`/etc/bash.bashrc` 与 `~/.bashrc`）：
  - 若 `$HOME/.local/bin` 存在则加入 `$PATH`（去重）
  - 别名：
    ```sh
    alias ls='eza -g --icons --git --group-directories-first'
    alias ll='eza -glh --icons --git --group-directories-first'
    alias l='eza -glah --icons --git --group-directories-first'
    alias lt='eza --tree --level=2 --icons'
    alias cat='bat -pp'
    ```
  - 交互式 SSH 登录默认进入 `/workspace`，不停留在 `$HOME`
- **sshd**（仅公钥登录）：
  - `PermitRootLogin prohibit-password`、`PasswordAuthentication no`
  - `PermitEmptyPasswords no`、`KbdInteractiveAuthentication no`
  - `AuthenticationMethods publickey`、`AllowUsers root`
  - 不允许 tty console 登录（容器内不启动 getty，sshd 不使用 PAM）；
    SSH 会话保留 PTY 以支持 vim/herdr 等 TUI
  - 主机密钥与 `authorized_keys` 位于 `/root/.ssh/`（随 `/root` bind mount 持久化）
- **supervisord** 作为 **PID 1**，管理 sshd（`sshd -D -e`）
- **/workspace**：声明为 volume，并由 compose bind mount 映射宿主机目录
- **/root**：bind mount 宿主机目录，首次为空时由容器写入初始内容；
  后续启动不覆盖宿主机已有文件，方便持久化与直接在宿主机编辑

## 架构

```text
debian-tui 容器（root）
  ├─ supervisord (PID 1)
  │    └─ sshd :22（仅 root 公钥登录，PTY 可用）
  ├─ /workspace   ← bind mount 宿主机目录（SSH 登录默认 cwd）
  └─ /root        ← bind mount 宿主机目录（.bashrc/.profile/.vimrc/.ssh/...）
```

## 使用

准备宿主机目录（文件会由容器以 root 身份写入，建议目录本身归 root）：

```bash
sudo mkdir -p /srv/debian-tui/root /srv/debian-tui/workspace
```

配置环境变量：

```bash
cp .env.example .env
$EDITOR .env
```

至少设置 `SSH_AUTHORIZED_KEYS`，例如：

```dotenv
SSH_AUTHORIZED_KEYS="ssh-ed25519 AAAA... your-key-comment"
SSH_PORT=22222
```

启动并登录：

```bash
docker compose up -d
ssh -p 2222 root@<host>
```

或者不经过 compose：

```bash
docker run -d --name debian-tui --restart unless-stopped \
  -p 2222:22 \
  -e SSH_AUTHORIZED_KEYS="ssh-ed25519 AAAA... your-key-comment" \
  -v /srv/debian-tui/workspace:/workspace \
  -v /srv/debian-tui/root:/root \
  ghcr.io/mrleecha/debian-tui:latest
```

### 首次启动与宿主机持久化

- 宿主机 `/root` 对应目录为空时，entrypoint 会把镜像内的种子文件
  （`.bashrc`、`.profile`、`.bash_logout`、`.vimrc`）复制进去，并生成
  `~/.ssh/ssh_host_ed25519_key`（及 `.pub`）。若设置了 `SSH_AUTHORIZED_KEYS`，
  还会生成 `~/.ssh/authorized_keys`。
- 再次启动时不会覆盖宿主机目录中已有文件（`cp -n` 语义），直接使用宿主机内容。
  因此可以在宿主机上直接编辑 `/root` 目录里的配置，重启容器后仍然生效。
- `SSH_AUTHORIZED_KEYS` 只在 `~/.ssh/authorized_keys` 不存在或为空时写入；
  一旦已有非空 `authorized_keys`，以宿主机文件为准（可将其删除后重启以重新生成）。
- 为了让 sshd 的 `StrictModes` 通过，entrypoint 会把 `/root` 与 `/root/.ssh`
  保持为 root 所有、且组/其他用户不可写；宿主机上编辑这些文件需要使用 `sudo`。
- `/root/.config/herdr` 等状态也会随 `/root` 持久化到宿主机。

### Workspace

- 容器内 `/workspace` 为工作区，compose 通过 bind mount 将 `${TUI_WORKSPACE}`
  映射到 `/workspace`。
- 交互式 SSH 登录后 shell 默认位于 `/workspace`；`docker exec` 的默认工作目录
  也是 `/workspace`。

### Herdr

Herdr 已安装为 `/usr/local/bin/herdr`。登录后执行：

```bash
herdr
```

## 构建与发布

GitHub Actions workflow（`.github/workflows/build.yml`）在以下时机构建
`linux/amd64` 与 `linux/arm64` 镜像并推送到 GHCR（tags：`latest`、`main`、`sha-*`）：

- push 到 `main`（涉及 Dockerfile / 配置脚本 / workflow 时）
- 手动 `workflow_dispatch`
- 每周一定时重建

本地构建：

```bash
docker build -t debian-tui:test .
```

Dockerfile 构建参数：

- `NODE_VERSION`（默认 `26.15.1`）
- `HERDR_VERSION`（默认 `latest`）
