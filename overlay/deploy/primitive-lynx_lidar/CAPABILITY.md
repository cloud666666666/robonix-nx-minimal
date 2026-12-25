---
description: Lynx S10 3D 激光雷达原语 — 把 rslidar_sdk 的 PointCloud2 声明为 lidar3d
---

# lynx_lidar — Lynx S10 3D lidar primitive

本机是 S10 标准版（非 Pro），只装有一颗 RoboSense Airy 雷达（`/airy_201`，前向竖装
pitch +90°），由 NX 上的 `rslidar_sdk`（`~/rslidar_ws`）驱动，已原生发布标准
`sensor_msgs/PointCloud2`：

| 话题 | frame | 说明 |
|---|---|---|
| `/airy_201/points` | `airy_201` | 前雷达（本机唯一一颗）— 竖装（pitch +90°），扫描面为竖直圆盘 |
| `/airy_202/points` | `airy_202` | Pro 的后雷达 — 平装（yaw 180°），水平 360° 圆盘；本机没有，驱动未配置 |
| `/LIDAR/POINTS` | — | 机器人 LIO 融合点云，仅感知栈运行时发布（备选） |

本原语确认流存活后，把其中一个话题声明为 `robonix/primitive/lidar/lidar3d`。

## 接口

### `robonix/primitive/lidar/lidar3d` — topic_out (`sensor_msgs/PointCloud2`)

单向输出流，指向配置的源话题（默认前雷达 `/airy_201/points`，竖直扫描）。

## 单雷达说明

本机（S10 标准版）只有一颗 `/airy_201`，本原语只驱动、只暴露这一路，不订阅也不
发布任何 `/airy_202` 话题；不需要双雷达 TF 对齐或点云融合。Pro 机型才有的后向
水平雷达不在本部署范围内。

## Config（部署清单 `config:`）

| key | default | 含义 |
|-----|---------|------|
| `points_topic` | `/airy_201/points` | 源点云话题（本机唯一的前雷达，竖直扫描；Pro 的后雷达才是 `/airy_202/points`） |
| `qos` | `reliable` | 声明的 QoS（rslidar_sdk 为 RELIABLE） |
| `sentinel_timeout_s` | `15.0` | 等待首帧点云的超时 |

## 注意

rslidar_sdk 节点起来并注册了发布者，但如果雷达没上电/没有 UDP 数据，话题上
不会真的有点云；本原语会保持 `Deferred` 直到点云真正流动。
