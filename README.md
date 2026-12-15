# Antigravity CLI Docker（远程控制无头守护进程）

参考官方文档 [Antigravity Remote Control](https://antigravity.google/docs/remote-control/) 构建的 **Antigravity CLI (`agy`) Docker 镜像**，以无头守护进程模式持续运行，随时通过 [https://antigravity.google.com](https://antigravity.google.com)（电脑或手机浏览器）远程控制与交互。

特别针对 **群晖 NAS（Synology DSM Container Manager）** 做了开箱即用优化。

---

## 特性亮点

- **无需 `systemd` / 特权模式**：通过 `tini` + `agy remote-control serve` 在容器前台直接运行无头守护进程，日志直出 `docker logs`，`docker stop` 优雅秒退。
- **首次启动免重启自动拉起**：容器启动时若尚未登录，会保持运行并打印登录提示；你在终端执行 `agy login --no-browser` 完成授权后，几秒内自动拉起远程控制守护进程。
- **群晖 NAS 友好**：
  - 支持 `PUID` / `PGID`（兼容群晖默认 `1026:100`，自动复用系统已有的 `users` 组 GID `100`）。
  - 内置权限自动降级封装脚本（`/usr/local/bin/agy`）：即使你在群晖 Container Manager 的 **终端机**（默认 `root`）里直接执行 `agy login --no-browser`，也会自动以 `PUID:PGID` 和 `HOME=/config` 运行，不会弄乱 `/config` 目录权限。
  - 单一 `/config` 目录持久化所有登录凭证、配置、会话记录与日志；`/workspace` 挂载项目工作目录。
  - 原生支持 `TZ` 时区与 `HTTP_PROXY` / `HTTPS_PROXY` 代理环境变量。
- **开箱即用开发工具链**：基于 `debian:bookworm-slim`（glibc），预装 `agy`、`git`、`gh`（GitHub CLI）、`node` 22 LTS / `npm`、`python3` / `pip` / `venv`、`ripgrep`、`jq`、`curl`、`openssh-client`、`nano`。
- **多架构自动构建**：GitHub Actions 每周自动构建并推送 `linux/amd64` 与 `linux/arm64` 镜像到 GHCR（支持 x86 与 ARM64 群晖机型）。

---

## 快速开始（群晖 NAS / Container Manager）

### 1. 准备目录与确认 UID/GID

在群晖 **File Station** 中创建两个目录（路径可自定义）：

- `/volume1/docker/antigravity/config`（用于持久化登录状态与配置）
- `/volume1/docker/antigravity/workspace`（用于存放让 Agent 操作的代码/项目文件）

如需确认你的群晖账号 UID/GID，可通过 SSH 登录群晖执行 `id`（默认管理员通常为 `PUID=1026`、`PGID=100`）。

### 2. 在 Container Manager 中创建项目

打开群晖 **Container Manager → 项目 → 新增**，将本仓库的 [`docker-compose.yml`](./docker-compose.yml) 粘贴进去，并按需修改环境变量和目录映射：

```yaml
services:
  antigravity-cli:
    image: ghcr.io/t1m2h0u/antigravity-cli-docker:latest
    container_name: antigravity-cli
    hostname: synology-agy
    restart: unless-stopped
    environment:
      - PUID=1026
      - PGID=100
      - TZ=Asia/Shanghai
      - AGY_INSTANCE_NAME=synology-agy
      - AGY_WAIT_FOR_LOGIN=true
      # 如 NAS 需要通过代理访问 Google，请取消注释并填写你的代理地址：
      # - HTTP_PROXY=http://192.168.1.2:7890
      # - HTTPS_PROXY=http://192.168.1.2:7890
      # - NO_PROXY=localhost,127.0.0.1
    volumes:
      - /volume1/docker/antigravity/config:/config
      - /volume1/docker/antigravity/workspace:/workspace
```

启动项目后，容器日志会提示尚未登录并进入等待状态。

### 3. 首次登录授权（仅需一次）

在群晖 **Container Manager → 容器 → 选中 `antigravity-cli` → 打开终端机 → 新增（`/bin/bash`）**，运行：

```bash
agy login --no-browser
```

（或在 SSH 中运行 `docker exec -it antigravity-cli agy login --no-browser`）

1. 终端会打印一条 Google OAuth 登录链接，复制到你的电脑或手机浏览器中打开。
2. 使用你的 Google 账号完成登录授权，页面会给出授权码（Authorization Code）。
3. 将授权码（或完整回调 URL）粘贴回容器终端并按回车。
4. 登录成功后，容器入口脚本会在 5 秒内自动检测到登录态并启动无头远程控制守护进程（容器健康状态随之变为 `healthy`）。

### 4. 通过网页或手机远程控制

1. 在任意设备的浏览器打开 **[https://antigravity.google.com](https://antigravity.google.com)**（手机端可将其添加到主屏幕以接收推送通知）。
2. 使用与第 3 步相同的 Google 账号登录。
3. 在左下角（手机端在顶部栏）的 **Instance Switcher（实例切换器）** 中选择 `synology-agy`（即你设置的 `AGY_INSTANCE_NAME`）。
4. 即可在浏览器中直接操控 NAS 容器内的 Antigravity Agent，操作 `/workspace` 中的项目文件。

---

## 快速开始（通用 Docker Compose / 本地构建）

```bash
git clone https://github.com/t1m2h0u/antigravity-cli-docker.git
cd antigravity-cli-docker
cp .env.example .env
# 编辑 .env 调整 PUID/PGID、AGY_INSTANCE_NAME、代理和挂载路径

# 拉取 GHCR 预构建镜像并启动
docker compose up -d

# 如需本地自行构建，取消 docker-compose.yml 中 build 注释后执行：
# docker compose up -d --build

# 首次登录授权
docker compose exec antigravity-cli agy login --no-browser

# 查看运行日志
docker compose logs -f
```

---

## 环境变量说明

| 变量名 | 默认值 | 说明 |
| --- | --- | --- |
| `PUID` | `1000`（Compose 中默认 `1026`） | 容器内运行 `agy` 的用户 UID |
| `PGID` | `1000`（Compose 中默认 `100`） | 容器内运行 `agy` 的用户组 GID |
| `TZ` | `UTC`（Compose 中默认 `Asia/Shanghai`） | 容器时区 |
| `AGY_INSTANCE_NAME` | 留空（由 `agy` 自动生成） | 显示在 `antigravity.google.com` 的机器名（写入 `/config/.gemini/config/config.json` 的 `userSettings.cliRemoteControlHostname`） |
| `AGY_WAIT_FOR_LOGIN` | `true` | 未登录时是否保持容器运行等待 `agy login --no-browser`；设为 `false` 则立即退出（适合 CI/K8s） |
| `AGY_LOGIN_POLL_INTERVAL` | `5` | 等待登录时的轮询间隔（秒） |
| `AGY_CLI_DISABLE_AUTO_UPDATE` | `true` | 禁用容器内二进制自更新（推荐保持 `true`，通过拉取新镜像升级） |
| `HTTP_PROXY` / `HTTPS_PROXY` / `NO_PROXY` | 留空 | 可选网络代理配置 |

---

## 持久化目录结构（`/config`）

容器将 `HOME` 设为 `/config`，因此所有持久化状态都集中在宿主机映射的单个配置目录下，方便备份与编辑：

```text
/config/
├── .gemini/
│   ├── config/
│   │   └── config.json               # 包含 cliRemoteControlHostname（实例名称）
│   └── antigravity-cli/
│       ├── settings.json             # CLI 行为与权限策略配置
│       └── log/                      # CLI 运行日志
├── .config/                          # XDG 配置（含 gh 等工具配置）
├── .local/share/                     # XDG 数据目录（含凭证 fallback 存储）
└── .gitconfig                        # 可自行配置 Git 用户名和邮箱
```

---

## 常用维护操作

- **检查登录状态**：
  ```bash
  docker exec antigravity-cli agy login --status
  ```
- **退出当前账号 / 切换账号**：
  ```bash
  docker exec antigravity-cli agy logout
  docker restart antigravity-cli
  docker exec -it antigravity-cli agy login --no-browser
  ```
- **修改机器显示名称**：
  修改环境变量 `AGY_INSTANCE_NAME` 并重建/重启容器即可生效。
- **自定义 Agent 权限策略**：
  默认采用官方安全策略（高风险命令会在 `antigravity.google.com` 页面请求你点击确认）。你可以直接编辑宿主机映射目录下的 `.gemini/antigravity-cli/settings.json` 自定义 allow/deny 规则（参考 [Antigravity Permissions 文档](https://antigravity.google/docs/permissions)）。
- **升级到最新版 Antigravity CLI**：
  本仓库的 GitHub Actions 每周一会自动拉取最新版 `agy` 并构建推送多架构镜像（也可以在仓库 Actions 页面手动点击 **Run workflow** 立即构建）。群晖只需重新拉取 `latest` 镜像并重建容器：
  ```bash
  docker compose pull && docker compose up -d
  ```

---

## 常见问题排查

1. **`antigravity.google.com` 看不到实例**
   - 检查容器日志 `docker logs antigravity-cli`，确认已完成登录且出现 `Launching Antigravity Remote Control headless daemon`。
   - 确认浏览器登录的 Google 账号与 `agy login --no-browser` 使用的是**同一个账号**。
   - 确认 NAS 能够正常访问 Google 服务（若使用代理，请确认 `HTTP_PROXY` / `HTTPS_PROXY` 指向宿主机局域网 IP 而非容器内的 `127.0.0.1`）。
2. **关于容器内的 Terminal Sandbox 与 `auto` 模式**
   - 根据官方文档，Linux 容器默认禁用非特权用户命名空间（unprivileged user namespaces），因此 `agy` 内置的 OS 级 Terminal Sandbox 在普通 Docker 容器中不可用，Agent 会自动回退为标准审批模式（由 Docker 容器本身提供隔离边界）。
3. **群晖 `/workspace` 挂载目录无写入权限**
   - 请确认 `PUID` / `PGID` 与群晖共享文件夹所有者一致，或在群晖 File Station 中为对应共享文件夹授予该用户的读写权限。
