# Robonix NX minimal runtime: camera-free mapping + navigation + client gateway.
# Built for linux/arm64 (Jetson Orin NX, Ubuntu 22.04 userland). The host-built
# runtime/ tree is assembled by scripts/export-host-runtime.sh.
FROM docker.m.daocloud.io/library/ubuntu:22.04

ARG APT_MIRROR=mirrors.tuna.tsinghua.edu.cn
ARG DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    HOME=/home/nvidia \
    PYTHONDONTWRITEBYTECODE=1 \
    PATH=/home/nvidia/.local/bin:/home/nvidia/.cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Runtime libraries needed by the bundled ROS 2 Humble / RTAB-Map / Nav2 /
# lidar / FAST-LIO binaries. The list is generated from ELF NEEDED entries of
# the staged runtime; python3-yaml is required by the deployment launcher and
# mapping bridge. No compilers or GPU/CUDA userspace is installed here.
COPY apt-packages.txt /tmp/apt-packages.txt
RUN set -eux; \
    sed -ri 's#https?://(ports\.)?(archive\.|security\.)?ubuntu\.com/ubuntu-ports#http://'"${APT_MIRROR}"'/ubuntu-ports#g; s#https?://(ports\.)?(archive\.|security\.)?ubuntu\.com/ubuntu#http://'"${APT_MIRROR}"'/ubuntu#g' /etc/apt/sources.list; \
    printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d; chmod +x /usr/sbin/policy-rc.d; \
    apt-get update; \
    xargs -r apt-get install -y --no-install-recommends < /tmp/apt-packages.txt; \
    groupadd --gid 1000 nvidia || true; \
    useradd --no-create-home --home-dir /home/nvidia --shell /bin/bash --uid 1000 --gid 1000 nvidia || true; \
    rm -rf /var/lib/apt/lists/* /tmp/apt-packages.txt /usr/sbin/policy-rc.d

# The runtime payload is a pruned snapshot of the already verified NX stack:
# Robonix 1.1.0 (c95ae5e0) binaries + client_gateway, /opt/ros/humble with
# RTAB-Map/Madgwick/Nav2, drdds/rslidar/FAST-LIO overlays, four primitives, the
# two built service caches, and the minimal host Python deps for mapping.
COPY --chown=1000:1000 runtime/ /
COPY --chown=1000:1000 config/robonix_manifest.nx.yaml /home/nvidia/robot-deep_robotics-lynx_s10/robonix_manifest.nx.yaml
COPY --chown=1000:1000 scripts/entrypoint.sh /usr/local/bin/nx-minimal-entrypoint
RUN chmod 0755 /usr/local/bin/nx-minimal-entrypoint /home/nvidia/robot-deep_robotics-lynx_s10/start.sh /home/nvidia/robot-deep_robotics-lynx_s10/stop.sh /home/nvidia/robot-deep_robotics-lynx_s10/scripts/mapping-native-python /home/nvidia/.cargo/bin/rbnx; \
    mkdir -p /home/nvidia/robot-deep_robotics-lynx_s10/logs /home/nvidia/.robonix/maps /home/nvidia/.robonix/scene; \
    chown -R 1000:1000 /home/nvidia/robot-deep_robotics-lynx_s10/logs /home/nvidia/.robonix/maps /home/nvidia/.robonix/scene

USER 1000:1000
WORKDIR /home/nvidia/robot-deep_robotics-lynx_s10
EXPOSE 7870 8091 50051
HEALTHCHECK --interval=30s --timeout=5s --start-period=180s --retries=3 \
  CMD curl -fsS http://127.0.0.1:7870/api/v1/health >/dev/null || exit 1
STOPSIGNAL SIGINT
ENTRYPOINT ["/usr/local/bin/nx-minimal-entrypoint"]
