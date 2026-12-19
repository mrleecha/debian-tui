# debian-tui

基于 `debian:13-slim` 的 TUI 日常使用镜像，内置 **Herdr TUI**、Node.js 26、
Dropbear SSH、`eza`/`bat`、`gh` 等工具，以及系统级字体
**Helix Mono**（首选）和 **Maple Mono NF CN**（次选/CJK fallback）。

镜像由 **GitHub Actions** 构建并发布到 GitHub Container Registry（GHCR），同时支持
`linux/amd64` 与 `linux/arm64`：

```text
ghcr.io/mrleecha/debian-tui:latest
```

## 镜像内容

- Base：`debian:13-slim`（Debian 13 trixie，不含 systemd 包与 `systemctl`；
  base 自带的 `libsystemd0` 共享库和少量由 apt/dpkg 等安装的 unit 文件除外）
- **Node.js 26**：官方 Linux 二进制（x64/arm64，`v26.15.1`，SHA256 校验）；
  `include/node/openssl/archs` 只保留当前目标架构（`linux-x86_64` / `linux-aarch64`）
- 系统包：`bash`、`ca-certificates`、`curl`、`wget`、`gettext`、`gh`、
  `git`、`jq`、`net-tools`、`lsof`、`eza`、`bat`、`dropbear`、`procps`、
  `python3`、`ripgrep`、`supervisor`、`vim`；另外安装 `fontconfig`、`unzip`
  用于安装系统字体，`libatomic1` 为 Node.js 运行所需（Debian 的 `bat` 二进制名为 `batcat`，已建立
  `/usr/local/bin/bat` 软链）；不安装 `ffmpeg` 以减小镜像体积
  - 用 `dropbear` 替代 `openssh-server`，因为 Debian 13 的 `openssh-server`
    依赖 `systemd | systemd-standalone-sysusers | systemd-sysusers`，会间接拉入
    完整 systemd；`dropbear` 只依赖 libc/libtomcrypt/libtommath/zlib 等基础库
- **Herdr TUI**：latest（SHA256 校验，x86_64/aarch64 静态二进制）
- **系统字体**（安装到 `/usr/share/fonts/truetype/`，不在 `$HOME` 下，
  每个字体仅保留 Regular、Bold、Italic、BoldItalic 四个字重）：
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
- **Dropbear SSH**（仅公钥登录）：
  - 监听端口由 `SSH_PORT` 环境变量决定（镜像默认 `22`；compose 中设为 `2222`），
    entrypoint 校验后由 supervisord 以 `dropbear -p` 传入
  - 启动参数含 `-s`（禁用所有密码登录），且不使用 `-B`（不允许空密码），
    因此只能使用 SSH public key 登录 root
  - 不允许 tty console 登录（容器内不启动 getty，Dropbear 不使用 PAM）；
    SSH 会话保留 PTY 以支持 vim/herdr 等 TUI；此限制不影响
    `docker exec container_name sh`（`docker exec` 不经过 SSH 服务）
  - host key `/root/.ssh/dropbear_ed25519_host_key` 由 `dropbearkey` 生成，位于
    `/root/.ssh/`（随 `/root` bind mount 持久化）；`authorized_keys` 不通过环境变量
    初始化，首次启动后由用户自行添加到 `/root/.ssh/authorized_keys`
  - Dropbear 不使用 `sshd_config`，也没有内置 SFTP server；如需 SFTP 请另行安装
    其他 SFTP server
- **supervisord** 作为 **PID 1**，管理 dropbear（`dropbear -F -E`）
- **/workspace**：声明为 volume，并由 compose bind mount 映射宿主机目录
- **/root**：bind mount 宿主机目录，首次为空时由容器写入初始内容；
  后续启动不覆盖宿主机已有文件，方便持久化与直接在宿主机编辑

## 架构

```text
debian-tui 容器（root）
  ├─ supervisord (PID 1)
  │    └─ dropbear :${SSH_PORT}（仅 root 公钥登录，PTY 可用）
  ├─ /workspace   ← bind mount 宿主机目录（SSH 登录默认 cwd）
  └─ /root        ← bind mount 宿主机目录（.bashrc/.profile/.vimrc/.ssh/...）
```

## 使用

准备宿主机目录（文件会由容器以 root 身份写入，建议目录本身归 root）：

```bash
sudo mkdir -p /srv/debian-tui/root /srv/debian-tui/workspace
```

启动容器：

```bash
docker compose up -d
```

首次启动后，容器会生成 `/srv/debian-tui/root/.ssh/dropbear_ed25519_host_key`。
此时把你的 SSH 公钥加入宿主机上的 `authorized_keys`：

```bash
sudo install -d -m 700 /srv/debian-tui/root/.ssh
cat ~/.ssh/id_ed25519.pub | sudo tee -a /srv/debian-tui/root/.ssh/authorized_keys >/dev/null
sudo chmod 600 /srv/debian-tui/root/.ssh/authorized_keys
sudo chown root:root /srv/debian-tui/root/.ssh/authorized_keys
```

登录：

```bash
ssh -p 2222 root@<host>
```

（Dropbear 与 OpenSSH 客户端兼容，直接用系统自带的 `ssh` 客户端即可。）

compose.yaml 中 `environment.SSH_PORT` 只控制容器内 dropbear 端口，
`ports` 是独立的宿主机端口映射（默认 `2222:2222`）；如果修改 `SSH_PORT`，
需要自行把 `ports` 的容器侧端口同步改成相同值。
不需要 `.env` 文件；宿主机目录直接写在 compose.yaml 里
（默认 `/srv/debian-tui/workspace` 与 `/srv/debian-tui/root`），按需修改即可。
`init: false` 是为了防止 Compose 注入 `docker-init` 成为 PID 1，确保
supervisord 仍是 PID 1（Compose 默认即为 false，这里显式写出）。

或者不经过 compose（注意 `SSH_PORT` 与容器端口映射保持一致）：

```bash
docker run -d --name debian-tui --restart unless-stopped \
  -p 2222:2222 \
  -e SSH_PORT=2222 \
  -v /srv/debian-tui/workspace:/workspace \
  -v /srv/debian-tui/root:/root \
  ghcr.io/mrleecha/debian-tui:latest
```

### 首次启动与宿主机持久化

- 宿主机 `/root` 对应目录为空时，entrypoint 会把镜像内的种子文件
  （`.bashrc`、`.profile`、`.bash_logout`、`.vimrc`）复制进去，并用
  `dropbearkey` 生成 `~/.ssh/dropbear_ed25519_host_key`。
- 再次启动时不会覆盖宿主机目录中已有文件（`cp -n` 语义），直接使用宿主机内容。
  因此可以在宿主机上直接编辑 `/root` 目录里的配置，重启容器后仍然生效。
- `authorized_keys` 完全由用户在宿主机管理。entrypoint 只会在该文件已存在时
  修正权限（`0600`）和属主（`root:root`）。
- 为了让 Dropbear 正常读取，entrypoint 会把 `/root` 与 `/root/.ssh` 保持为
  root 所有、且组/其他用户不可写；宿主机上编辑这些文件需要使用 `sudo`。
- `/root/.config/herdr` 等状态也会随 `/root` 持久化到宿主机。

### Workspace

- 容器内 `/workspace` 为工作区，compose 通过 bind mount 将
  `/srv/debian-tui/workspace` 映射到 `/workspace`。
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
