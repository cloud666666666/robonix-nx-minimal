# 验证记录

## v0.2.1 — 2026-12-25（脱敏重发版）

- **镜像**：`robonix-nx-minimal:v0.2.1` 与 `robonix-nx-minimal:local` 指向同一镜像，ID `sha256:b82cdfff5bb3e061d8b7082c08231603108fee35dc9a8bce5e7543d1ee89bcd1`，大小 `2,217,177,231` bytes，架构 `linux/arm64`，created `2026-12-25T03:18:50.238135367Z`。根文件系统仅 1 层，不继承早期含个人元数据的下层。
- **脱敏构建**：在隔离的 staging 容器中对 10 个部署/原语清单中的个人维护者信息作替换，移除 6 个旧 manifest 备份；清除 staging 内的构建辅助脚本后导出扁平文件系统并用 `docker import` 恢复原运行配置。导入后的 User、Workdir、Entrypoint、ExposedPorts、StopSignal、Healthcheck、Env、Labels、Volumes 与原镜像功能配置一致。通用占位身份为 `Robonix Maintainers <maintainers@robonix.invalid>`，不包含真实个人邮箱。
- **镜像扫描**：只读遍历 `/home/nvidia`、`/opt`、`/usr/local`、`/etc`、`/tmp`、`/var/tmp`、`/root`，共检查 50,020 个文件、1,276,081,277 bytes。用机载 `.env` 的真实 Pilot Key 在容器内仅作内存比对，命中 0；个人元数据标记命中 0；通用 `sk-` 形式候选 0；非预期 `.env` 0；交付镜像 `/tmp` 为空。扫描脚本与真实 Key 均未写入镜像。
- **离线归档**：`robonix-nx-minimal-v0.2.1-linux-arm64.tar.gz`，`750,247,013` bytes，SHA256 `855851c6f9e203cad965d83ea253c1be8f840b5f0f1c93dcf314360f1425d838`，`gzip -t` 通过并校验本地下载副本。镜像环境仍只有 `PATH`、`LANG`、`LC_ALL`、`HOME`、`PYTHONDONTWRITEBYTECODE`，不含 VLM/Pilot 密钥。
- **NX 部署**：在保留 named volumes 的前提下用新镜像重建容器，容器 ID `d83d080fad5eb391e78b0fc319d4b3f19e39571e217506335f95a8298edbdf21`；状态 `running / healthy / RestartCount=0`。 Gateway 与 Scene HTTP 返回 200；Atlas、Executor、Soma、四足、雷达、FASTLIO、IMU、Pilot、Liaison、Scene、mapping、Nav2、Client Gateway 全部 ACTIVE。
- **Scene 默认与动态绑定**：`POST http://127.0.0.1:8091/api/load`，body `{"map_id":"aiit_27","mode":"localization"}` 返回 `ok=true`；Scene `map_binding` 自动变为 `{map_id:"aiit_27", mode:"localization", generation:1, source:"lifecycle", map_type:"indoor"}`，恢复持久标注 `{id:"anno.ee208c06", kind:"region", name:"茶水间", stale:false}`，objects 仅 robot。未设置静态 `SCENE_MAP_ID`；冷启先暂时使用 `default`，第一个命名地图由 lifecycle 采纳。之后在客户端 Scene → 地图库 Load 可切图并重绑标注分区。
- **验收边界**：本次只读遥测、服务健康、地图加载与标注恢复，不下发运动指令，未重新做整机运动/断电/Wi-Fi恢复测试。宿主 Wi-Fi 驱动、固件与 `.env` 均由宿主机管理，不烘焙进镜像；真实 Key 如曾通过旧 Release、日志或其他非可信渠道流出，必须在服务商侧轮换。

## v0.1.0 — 2026-12-23（历史摘要）

首个自包含 `linux/arm64` 离线包，含 ROS 2 Humble、DRDDS、雷达/FASTLIO/IMU/四足原语、mapping、Nav2 和 Client Gateway；目标机无需预装 ROS/Robonix。旧版不含 Scene、无我们的动态绑定修复和四足更新，打包脚本仅留作历史。请使用 v0.2.1 的 Release 归档部署。
