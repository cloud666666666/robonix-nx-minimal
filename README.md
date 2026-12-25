# Robonix NX Minimal

DeepRobotics Lynx S10 + Jetson Orin NX（aarch64，Ubuntu 22.04）的 Robonix 相机精简部署包。**v0.2.1（脱敏重发版）** 把当前验证过的建图、定位、Scene 默认可视化、导航与客户端接入固化为一个可离线导入的 Docker 镜像；硬件驱动仍直接访问宿主机上的四足、雷达和无线/有线网络。

> **直接部署请下载 GitHub Release 中的镜像归档**：`robonix-nx-minimal-v0.2.1-linux-arm64.tar.gz`。Git 保存可审计源码和构建记录，不以普通 Git blob 分发 GB 级镜像；`overlay/` 是打进 v0.2.1 镜像的当前源码快照，`release/` 保存镜像元数据与脱敏构建记录。

## v0.2.1 包含什么

- 框架与网关：Robonix `1.1.0` (`c95ae5e0`)、Atlas、Executor、Soma、Pilot、Liaison、Client Gateway。
- 原语：`lynx_quadruped`（上游 f073a1f 之后的当前部署版，含 DRDDS↔ROS 2 桥与导航模式恢复）、`lynx_lidar`、`lynx_fastlio`、`lynx_imu`。
- 服务：RTAB-Map mapping、Nav2 navigation，以及默认启用的 **Scene 场景服务**（`50107`，无摄像头时自动使用几何层）。
- 已部署的可靠性修复：Scene 冷启动暂以 `default` 启动，收到 mapping 的首次命名地图后仅采纳一次；之后的外部切图仍受 drift 保护；客户端 Scene 地图库的 Load 会主动重绑标注分区。FastLIO 的位移跳变误判 guard 已移除，避免移动途中永久静默 `/fastlio/odom`。
- 环境：ROS 2 Humble、DRDDS overlay、rslidar/Airy 驱动、FAST-LIO、Scene 精简 venv、必要系统库。无 Orbbec 相机 SDK、无 CUDA/torch、无密钥、无旧会话日志或崩溃转储。
- 脱敏重发：v0.2.1 将文件系统压成单一镜像层，不再携带较早打包基线的历史层；部署与包清单中的个人维护者信息已替换为通用项目身份，6 份旧 manifest 备份和构建辅助脚本不进入镜像。Pilot 的真实密钥仍只在本机 `.env` 注入，不在镜像或仓库中。

已确认保留的持久数据在 named volumes：`nx-maps`（不可变地图）、`nx-scene`（地图标注/对象/视图）、`nx-logs`。重新创建容器不会丢这些卷；新镜像首次以空会话启动时是新的 mapping 会话，可在客户端 Scene → 地图库加载已保存地图（当前板载 `aiit_27`，含“茶水间”标注）。

## 运行要求

- Jetson Orin NX / linux-arm64，Ubuntu 22.04 用户态；x86 主机只能保存/转发镜像，不能运行。
- Docker 与 Docker Compose v2；镜像自包含 ROS/Robonix，目标机不需要预装这些。
- 有线 `eno1` 为机器人专网静态 `10.21.33.100/24`（`never-default yes`）；无线/默认路由留给管理网络。若全新板卡尚未设置，可使用 `scripts/setup-host-network.sh eno1`。机器人 `10.21.33.103`、雷达 `10.21.33.201` 应可达。
- 机器人断电、可靠竖立并具备急停条件；首次冷启动约 90–110 秒全部组件才 ACTIVE（含 Scene、Nav2、client_gateway）。

## 快速部署（v0.2.1）

从 [Releases](https://github.com/cloud666666666/robonix-nx-minimal/releases) 下载归档及校验值。仓库已跟踪的 compose 默认使用 `robonix-nx-minimal:local`；归档同时带 `v0.2.1` 与 `local` 两个 tag。

```bash
mkdir -p artifacts
# 将下载的两个文件放到 artifacts/：tar.gz 与同名 .sha256
cd artifacts
sha256sum -c robonix-nx-minimal-v0.2.1-linux-arm64.tar.gz.sha256
cd ..
sudo docker load -i artifacts/robonix-nx-minimal-v0.2.1-linux-arm64.tar.gz
sudo docker image inspect robonix-nx-minimal:v0.2.1 --format '{{.Id}} {{.Size}}'
# 可选：为 Pilot 配置 VLM；不给 Key 时其他组件仍可用（只影响智能对话）。
cp -n .env.example .env
# 编辑 .env：VLM_BASE_URL / VLM_API_KEY / VLM_MODEL。不要提交该文件。
sudo docker compose up -d --no-build
sudo docker ps --filter name=robonix-nx-minimal
```

已有 `robonix-nx-minimal:local` 旧容器时，先备份需要的文件，再用上面的 `docker load` 更新 tag，最后 `sudo docker compose up -d --force-recreate --no-build`。当前 NX 已运行 v0.2.1，健康且无重启；named volumes 保留。旧 v0.2.0 预览包含个人元数据，已撤下，不应继续部署或分发。

### 验证

```bash
sudo docker inspect robonix-nx-minimal --format '{{.State.Health.Status}} restarts={{.RestartCount}}'
curl -fsS http://127.0.0.1:7870/api/v1/health
sudo docker exec robonix-nx-minimal bash -lc \
 'curl -fsS http://127.0.0.1:50107/api/state | python3 -m json.tool | head'
```

预期：`healthy`、`restarts=0`、Gateway HTTP 200、日志里全部组件 `[ OK ] ... ACTIVE`（atlas、executor、soma、4 个 primitive、pilot、liaison、scene、mapping、nav2、client_gateway）。Scene HTTP `50107` 可用；页面“场景服务”按钮打开 3D/2D 地图与标注面板。

新卷或重开会话时 Scene 暂显示临时地图是正常的：通过客户端 **Scene → 地图库 → Load** 或调用 mapping `POST http://127.0.0.1:8091/api/load` `{"map_id":"aiit_27","mode":"localization"}` 载入已保存地图。v0.2.1 在新容器实测返回 `ok=true`，Scene 自动绑定 `aiit_27 / localization / generation=1 / source=lifecycle`，恢复区域标注“茶水间”。以后切换地图用客户端 Scene 地图库的 Load 即可，无需改配置或重启。

停止/重启：`sudo docker compose stop` / `sudo docker compose restart`（保留卷与会话）；`sudo docker compose down`（保留 named volumes，但下次是全新容器会话）。

## 网络契约

| 项 | 值 |
|---|---|
| NX `eno1` | `10.21.33.100/24`，静态、`ipv4.never-default yes`，不要设置默认路由 |
| 四足底盘 | `10.21.33.103`，导航模式状态口 `udp/30004`；监控心跳至少 1 Hz |
| RoboSense Airy | `10.21.33.201` |
| Gateway / Client UI | `0.0.0.0:7870`，仅可信局域网 |
| Scene HTTP/MCP | `50107`（在容器/主机 loopback 上由 gateway 和工作台访问） |
| 无线管理网络 | 保留默认路由；旧 RTL8822CE 驱动有高延迟/失联问题，当前板已用 USB AIC8800 卡，需先模式切换并加载 out-of-tree 驱动，细节在 `overlay/README.md` |

容器用 `network_mode: host` 与 `ipc: host`，DDS 发现、RTAB-Map/Nav2、底盘与雷达总线不能随意改 bridge。

## 仓库结构

```text
README.md / VERIFY.md / CHANGELOG.md      部署、验证、变更记录
docker-compose.yaml                       host 网络、names volumes、环境注入
Dockerfile / scripts/ / config/           v0.1.0 的源码构建/导出脚本（保留用于审计）
release/RELEASE_v0.2.1.md                脱敏、扁平化重建与导入记录
release/IMAGE_METADATA.json               最终镜像 ID/时间/大小/入口
overlay/                                  打进最终镜像的当前源码快照
  opt/robonix-scene/start_scene_lite.sh   Scene venv 启动器
  console/scene-system/                   带首图动态采纳/标注重绑的 Scene 源码
  console/scene-capabilities/             Atlas 的 16 份 Scene TOML 契约
  deploy/start.sh + robonix_manifest.nx.yaml + config/
  deploy/primitive-lynx_{quadruped,fastlio,imu,lidar}/   当前 primitive 源（不含生成物/crash dump）
artifacts/                                本地缓存的离线镜像归档（被 .gitignore 排除）
```

`release/RELEASE_v0.2.1.md` 记录本次在 NX 上实际执行的脱敏、单层扁平化和配置导入过程；镜像与归档的标识、大小和校验值见 `release/IMAGE_METADATA.json`。对外复现请用 Release 归档 `docker load`。这是已构建产物的发布仓库，不是可从零重建全部第三方依赖的源码构建工程。

### v0.1.0 旧脚本（历史）

`Dockerfile`、`scripts/export-host-runtime.sh`、`build-image.sh`、`save-image.sh` 是 v0.1.0 的打包流程，未包含后来的 Scene/驱动/四足修复。不要再把旧 `runtime/` 或旧 618 MiB 归档当成本次版本。`deploy.sh` 的历史路径/校验逻辑仍可用，但 v0.2.1 以 README 中的显式 `docker load` + `compose up` 为准。

## 已知边界与安全

- **无线**：AIC8800 USB 驱动/固件目前是手工加载与模块复制，模式切换不是 udev 持久规则；整机重启后需按 `overlay/README.md` 重新准备，或改用稳定的有线管理口。不要把 Wi-Fi 作为底盘实时控制链路。
- **Scene 无摄像头**：默认几何层，无 RGB-D 对象识别/重识别权重；有相机与权重时由 `SCENE_PERCEPTION_TIER` 等配置启用视觉能力，见源码 README。
- **运动链路安全**：机器人只有在 RL 控制态、导航 gait 与导航 usage-mode 三者都确认时才会接受 `/NAV_CMD`。不要为了“测试能不能发”绕过模式确认或急停；本次发布验收只做服务/地图/标注/遥测电平验证，不声称重新做过整机运动到位测试。
- **FASTLIO**：误判 guard 已移除，但底层 FASTLIO 在环境退化时仍可能产生异常位移/点云；保留 watchdog 需用修改后的安全版本（旧探针会造成 DDS 发现风暴，见 `overlay/README.md`），不要直接装回旧 timer。
- **发布范围**：镜像包含第三方系统/ROS/驱动组件，再分发前按其各自许可证审查；不要上传 `.env`、数据库或日志。仓库已忽略密钥与 artifacts。
- **密钥轮换**：曾在非可信渠道暴露过 `.env` 中 VLM Key 的话，应到对应服务商控制台撤销并换新；镜像脱敏不会使旧密钥失效。GitHub 旧提交或旧 Release 缓存也可能延迟清除，需要彻底清理时联系 GitHub Support。
