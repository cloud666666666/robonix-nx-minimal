#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""lynx_lidar — DeepRobotics Lynx S10 3D lidar primitive.

This deployment is an S10 standard (non-Pro) carrying ONE RoboSense Airy lidar,
driven by ``rslidar_sdk`` on the NX (``~/rslidar_ws``). That SDK already
publishes standard ``sensor_msgs/PointCloud2``:

    /airy_201/points  (frame ``airy_201``) — the only lidar, RELIABLE, VERTICAL scan (default source)

Pro's rear ``/airy_202/points`` (HORIZONTAL 360-deg scan) does not exist on
this machine and is not configured in the driver. Do not bind or subscribe it.

The robot's own ``/LIDAR/POINTS`` is the LIO-fused cloud and only publishes
while the onboard perception stack runs; it is the alternative when available.

This primitive exposes the single lidar (configurable) as
``robonix/primitive/lidar/lidar3d``.
"""
from __future__ import annotations

import logging
import os

from robonix_api import Primitive, Ok, Deferred

from sensor_msgs.msg import PointCloud2  # type: ignore

logging.basicConfig(
    level=os.environ.get("LYNX_LOG_LEVEL", "INFO"),
    format="[lynx_lidar] %(message)s",
)
log = logging.getLogger("lynx_lidar")

lynx_lidar = Primitive(id="lynx_lidar", namespace="robonix/primitive/lidar")


@lynx_lidar.on_init
def init(cfg):
    topic = cfg.get("points_topic", "/airy_201/points")
    qos = cfg.get("qos", "reliable")
    timeout = float(cfg.get("sentinel_timeout_s", 15.0))

    if not lynx_lidar.wait_for_topic(topic, PointCloud2, timeout):
        return Deferred(
            f"no sensor_msgs/PointCloud2 received on {topic} within {timeout}s "
            "(is rslidar_sdk running and the lidar returning points?)"
        )

    lynx_lidar.declare_ros2_topic("robonix/primitive/lidar/lidar3d", topic, qos=qos)
    log.info("lynx_lidar ready: lidar3d=%s (qos=%s)", topic, qos)
    return Ok()


@lynx_lidar.on_shutdown
def shutdown():
    return Ok()


if __name__ == "__main__":
    lynx_lidar.run()
