<div align="center">

# 🚀 Antigravity CLI Docker

**随时随地通过浏览器远程操控你的 Antigravity CLI 无头守护进程**

专为 **群晖 NAS（Synology Container Manager）** 与无头 Linux 服务器打造的 [Antigravity Remote Control](https://antigravity.google/docs/remote-control/) Docker 镜像

<p>
  <a href="https://github.com/t1m2h0u/antigravity-cli-docker/actions/workflows/docker-publish.yml">
    <img src="https://github.com/t1m2h0u/antigravity-cli-docker/actions/workflows/docker-publish.yml/badge.svg" alt="Build and Publish Docker Image" />
  </a>
  <img src="https://img.shields.io/badge/platform-linux%2Famd64%20%7C%20linux%2Farm64-2496ED?logo=docker&logoColor=white" alt="Multi-Arch" />
  <img src="https://img.shields.io/badge/base-debian%3Abookworm--slim-A81D33?logo=debian&logoColor=white" alt="Debian Bookworm" />
  <a href="https://antigravity.google/docs/remote-control/">
    <img src="https://img.shields.io/badge/docs-Remote%20Control-4285F4?logo=google&logoColor=white" alt="Antigravity Docs" />
  </a>
</p>

<p>
  <a href="#架构概览">架构概览</a> •
  <a href="#特性亮点">特性亮点</a> •
  <a href="#群晖-nas-快速部署">群晖部署</a> •
  <a href="#通用-docker-compose-部署">通用部署</a> •
  <a href="#环境变量">环境变量</a> •
  <a href="#常用运维命令">运维命令</a> •
  <a href="#常见问题">常见问题</a>
</p>

</div>

---

## 架构概览

容器直接以 `tini` + `agy remote-control serve` 在前台运行官方无头守护进程，无需 `systemd` 或特权模式。完成一次 OAuth 授权后，即可在电脑或手机打开 **[antigravity.google.com](https://antigravity.google.com)** 远程驱动容器内的 Agent 操作项目代码。

```mermaid
flowchart LR
    Web["🌐 电脑 / 手机浏览器<br/>antigravity.google.com"]
    Tunnel["☁️ Google Antigravity<br/>Remote Control 隧道"]

    subgraph Docker["🐳 Docker 容器 (Synology NAS / Linux)"]
        direction TB
        Daemon["⚙️ tini → agy remote-control serve<br/>非 root 运行 (PUID:PGID)"]
        Tools["🛠️ 开发工具链<br/>git · gh · gcloud · node 26 · python3 · rg · jq"]
        Daemon --- Tools
    end

    Config[("💾 /config<br/>凭证 · settings.json · 会话日志")]
    Workspace[("📁 /workspace<br/>宿主机挂载项目目录")]

    Web <--> Tunnel
    Tunnel <--> Daemon
    Daemon <--> Config
    Daemon <--> Workspace
```

---

## 特性亮点

| 维度 | 说明 |
| :--- | :--- |
| **🪶 轻量无头守护** | 通过 `tini` 直接托管 `agy remote-control serve` 前台进程，无需 `systemd` 或 `--privileged`，日志直出 `docker logs`，`docker stop` 毫秒级优雅退出。 |
| **🔄 免重启自动拉起** | 首次启动若未登录，容器保持在线并输出登录引导；完成 `agy login --no-browser` 后约 5 秒内自动拉起守护进程，无需手动重启容器。 |
| **🏠 群晖 NAS 深度适配** | 完整支持 `PUID` / `PGID`（兼容群晖默认 `1026:100`，自动复用系统 `users` 组 GID `100`）、`TZ` 时区与 `HTTP_PROXY` / `HTTPS_PROXY` 代理。 |
| **🛡️ 终端防权限污染** | 内置 `/usr/local/bin/agy` 权限自动降级封装：即使在群晖 Container Manager 的 `root` 终端机中执行命令，也会自动以 `PUID:PGID` 和 `HOME=/config` 运行。 |
| **📦 单目录持久化** | 所有登录凭证、实例名、权限配置与会话记录统一保存在 `/config`，便于群晖共享文件夹备份与迁移。 |
| **🏗️ 多架构按需自动构建** | GitHub Actions 每日检测官方最新 `agy` 版本，**仅在发现新版本时**自动构建并推送 `linux/amd64` + `linux/arm64` 镜像至 GHCR，兼容 Intel/AMD 与 ARM64 群晖机型。 |

<details>
<summary><strong>🔧 查看镜像预装开发工具链（基于 debian:bookworm-slim）</strong></summary>

| 分类 | 工具 | 说明 |
| :--- | :--- | :--- |
| **核心 CLI** | `agy` | Google Antigravity CLI（通过官方安装脚本安装，默认禁用容器内自更新） |
| **版本控制** | `git`, `gh`, `openssh-client` | 已预配置 `safe.directory '*'`，避免 NAS 挂载目录触发 Git 属主告警 |
| **云平台 CLI** | `gcloud` | Google Cloud CLI（通过 Google Cloud 官方 APT 源安装，支持 `amd64` / `arm64`） |
| **运行时** | `node` 26 LTS / `npm`, `python3` / `pip` / `venv` | 开箱支持常见前端、全栈与脚本开发任务 |
| **检索与处理** | `ripgrep` (`rg`), `jq`, `curl`, `tar`, `unzip`, `nano` | 高效代码搜索、JSON 处理与日常排查 |
| **容器基础** | `tini`, `gosu`, `tzdata`, `ca-certificates` | 信号转发、权限切换与时区支持 |

</details>

---

## 群晖 NAS 快速部署

### 第一步：准备挂载目录与确认 UID/GID

在群晖 **File Station** 中创建两个持久化目录（路径可按需调整）：

- `/volume1/docker/antigravity/config` — 存放登录凭证、`settings.json`、会话记录与日志
- `/volume1/docker/antigravity/workspace` — 挂载给远程 Agent 操作的代码与项目目录

> [!TIP]
> 群晖默认管理员账号通常为 `PUID=1026`、`PGID=100`（`users` 组）。如需确认准确数值，可通过 SSH 登录群晖后执行 `id` 查看。

### 第二步：在 Container Manager 创建项目

打开 **Container Manager → 项目 → 新增**，将以下配置粘贴到 `docker-compose.yml`（或直接使用仓库中的 [`docker-compose.yml`](./docker-compose.yml)）：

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
      # 如 NAS 需要代理访问 Google，取消下方注释并改为你的局域网代理地址：
      # - HTTP_PROXY=http://192.168.1.2:7890
      # - HTTPS_PROXY=http://192.168.1.2:7890
      # - NO_PROXY=localhost,127.0.0.1
    volumes:
      - /volume1/docker/antigravity/config:/config
      - /volume1/docker/antigravity/workspace:/workspace
```

启动项目后，容器日志会提示尚未登录并进入等待状态。

### 第三步：完成首次登录授权（仅需一次）

在群晖 **Container Manager → 容器 → 选中 `antigravity-cli` → 终端机 → 新增（`/bin/bash`）**，执行：

```bash
agy login --no-browser
```

> [!NOTE]
> 也可以通过 SSH 直接执行：`docker exec -it antigravity-cli agy login --no-browser`。由于内置了权限降级封装，无论以 `root` 还是普通用户执行，凭证都会正确归属于 `PUID:PGID`。

按终端提示完成 3 步：
1. 复制终端输出的 Google OAuth 链接，在电脑或手机浏览器中打开并登录你的 Google 账号。
2. 完成授权后，复制页面显示的 **Authorization Code（或完整回调 URL）**。
3. 粘贴回容器终端并按回车。约 **5 秒** 后入口脚本会自动检测到登录成功并启动远程控制守护进程，容器健康状态随之变为 `healthy`。

### 第四步：通过网页或手机远程交互

1. 在任意设备打开 **[https://antigravity.google.com](https://antigravity.google.com)**（手机端建议“添加到主屏幕”以开启任务通知）。
2. 使用与上一步相同的 Google 账号登录。
3. 点击左下角（移动端为顶部栏）的 **Instance Switcher（实例切换器）**，选择 `synology-agy`（即你配置的 `AGY_INSTANCE_NAME`）。
4. 开始远程对话与开发，Agent 默认工作目录为 `/workspace`。

---

## 通用 Docker Compose 部署

<details>
<summary><strong>💻 展开查看 Linux / macOS 命令行部署与本地构建步骤</strong></summary>

```bash
# 1. 克隆仓库并准备环境变量
git clone https://github.com/t1m2h0u/antigravity-cli-docker.git
cd antigravity-cli-docker
cp .env.example .env

# 2. 按需编辑 .env（修改 PUID/PGID、AGY_INSTANCE_NAME、挂载路径与代理）
nano .env

# 3. 拉取 GHCR 预构建镜像并后台启动
docker compose up -d

# （可选）如需本地自行构建镜像，取消 docker-compose.yml 中 build 注释后执行：
# docker compose up -d --build

# 4. 完成首次登录授权
docker compose exec antigravity-cli agy login --no-browser

# 5. 查看运行日志
docker compose logs -f
```

</details>

---

## 环境变量

| 变量名 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `PUID` | `1000`（Compose 默认 `1026`） | 容器内运行 `agy` 的用户 UID |
| `PGID` | `1000`（Compose 默认 `100`） | 容器内运行 `agy` 的用户组 GID |
| `TZ` | `UTC`（Compose 默认 `Asia/Shanghai`） | 容器时区 |
| `AGY_INSTANCE_NAME` | 留空（由 `agy` 自动生成） | 显示在 `antigravity.google.com` 的机器名称，写入 `userSettings.cliRemoteControlHostname` |
| `AGY_WAIT_FOR_LOGIN` | `true` | 未登录时是否保持容器等待授权；设为 `false` 则直接以非零状态退出（适合 K8s/CI） |
| `AGY_LOGIN_POLL_INTERVAL` | `5` | 等待登录时的轮询间隔（秒） |
| `AGY_CLI_DISABLE_AUTO_UPDATE` | `true` | 禁用容器内二进制自更新（推荐保持 `true`，通过拉取新镜像升级） |
| `HTTP_PROXY` / `HTTPS_PROXY` / `NO_PROXY` | 留空 | 可选 HTTP/HTTPS 代理设置 |

---

## 持久化目录结构

容器将 `HOME` 固定指向 `/config`，所有状态集中落在宿主机映射的单个配置目录下：

```text
/config/
├── .gemini/
│   ├── config/
│   │   └── config.json               # 实例名称 (userSettings.cliRemoteControlHostname)
│   └── antigravity-cli/
│       ├── settings.json             # CLI 行为与权限策略配置
│       └── log/                      # CLI 运行日志
├── .config/                          # XDG 配置目录（含 gh、gcloud 等工具配置）
├── .local/share/                     # XDG 数据目录（含凭证 fallback 存储）
└── .gitconfig                        # 可选：自行配置 Git user.name / user.email
```

---

## 常用运维命令

| 场景 | 命令 / 操作 |
| :--- | :--- |
| **查看登录状态** | `docker exec antigravity-cli agy login --status` |
| **查看实时日志** | `docker logs -f antigravity-cli` |
| **退出 / 切换账号** | `docker exec antigravity-cli agy logout && docker restart antigravity-cli`<br/>随后重新执行 `docker exec -it antigravity-cli agy login --no-browser` |
| **修改实例名称** | 修改环境变量 `AGY_INSTANCE_NAME` 并重建/重启容器即可生效 |
| **升级镜像版本** | `docker compose pull && docker compose up -d`（每日自动检测 `agy` 新版本并按需构建推送，也可在 Actions 手动触发） |
| **自定义权限策略** | 直接编辑宿主机 `/config/.gemini/antigravity-cli/settings.json`，规则参考 [Antigravity Permissions 文档](https://antigravity.google/docs/permissions) |

---

## 常见问题

<details>
<summary><strong>1. 在 <code>antigravity.google.com</code> 看不到我的 NAS 实例？</strong></summary>

- 查看容器日志 `docker logs antigravity-cli`，确认已出现 `Launching Antigravity Remote Control headless daemon` 且容器状态为 `healthy`。
- 确认网页端登录的 Google 账号与 `agy login --no-browser` 授权的是**同一个账号**。
- 确认 NAS 可正常访问 Google 服务；若使用代理，`HTTP_PROXY` / `HTTPS_PROXY` 必须填写**宿主机局域网 IP**（如 `http://192.168.1.2:7890`），而不能填写容器内的 `127.0.0.1`。

</details>

<details>
<summary><strong>2. 群晖匿名拉取 GHCR 镜像提示 <code>unauthorized</code>？</strong></summary>

- GitHub Packages 首次推送后可见性可能受仓库设置影响。请前往 GitHub 仓库右侧 **Packages → `antigravity-cli-docker` → Package settings** 将可见性设为 **Public**，或在群晖 Container Manager 注册表中配置 GitHub Personal Access Token（具备 `read:packages` 权限）。

</details>

<details>
<summary><strong>3. 容器内为何不可用 Terminal Sandbox 与 <code>auto</code> 模式？</strong></summary>

- 根据 [Antigravity Terminal Sandbox 文档](https://antigravity.google/docs/sandbox)，Linux 容器默认禁用非特权用户命名空间（unprivileged user namespaces），因此 `agy` 内置的 OS 级沙箱在普通 Docker 容器中会自动关闭并回退为标准审批模式；此时由 Docker 容器本身提供文件与进程隔离边界，高风险命令仍会在 `antigravity.google.com` 弹窗由你确认。

</details>

<details>
<summary><strong>4. 群晖 <code>/workspace</code> 挂载目录提示无写入权限？</strong></summary>

- 入口脚本仅自动修正 `/config` 属主，不会递归改动 `/workspace` 内的宿主机文件。请确保 `PUID` / `PGID` 与群晖共享文件夹属主一致，或在群晖 **File Station → 属性 → 权限** 中为该用户授予对应目录的读写权限。

</details>

---

<div align="center">
  <sub>基于 <a href="https://antigravity.google/docs/remote-control/">Google Antigravity Remote Control</a> 官方文档构建</sub>
</div>
