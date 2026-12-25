#!/usr/bin/env bash
# Run Scene from the Jetson venv without the inference/model downloads.
set -euo pipefail

PKG="${RBNX_PACKAGE_ROOT:-/home/nvidia/.local/share/robonix-console/robonix/system/scene}"
cd "$PKG"

set +u
source /opt/ros/humble/setup.bash
IDL_SETUP="/home/nvidia/robot-deep_robotics-lynx_s10/rbnx-boot/cache/service-map-rbnx/rbnx-build/codegen/ros2_idl/install/setup.bash"
if [[ -f "$IDL_SETUP" ]]; then
    source "$IDL_SETUP"
fi
set -u

API="$(rbnx path robonix-api 2>/dev/null || true)"
export PYTHONPATH="$API:$PKG/rbnx-build/codegen/proto_gen:$PKG/rbnx-build/codegen/robonix_mcp_types:$PKG${PYTHONPATH:+:$PYTHONPATH}"
export ROBONIX_ATLAS="${ROBONIX_ATLAS:-127.0.0.1:50051}"
export ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-73}"
export PYTHONDONTWRITEBYTECODE=1
# Mapping starts after Scene and may restore a saved map after boot; the
# watcher adopts that initial named map into the provisional default binding.
export SCENE_RESTORE_ON_START="${SCENE_RESTORE_ON_START:-true}"

# Keep the default activation usable without ML weights or extra services.
export SCENE_WEB_PORT="${SCENE_WEB_PORT:-50107}"
# The Windows client opens the published URL directly; loopback inside the
# container is not reachable from the LAN.
export SCENE_WEB_HOST="${SCENE_WEB_HOST:-0.0.0.0}"
export SCENE_WEB_VIEWER="${SCENE_WEB_VIEWER:-off}"
export SCENE_OBJECT_MEMORY_ENABLED="${SCENE_OBJECT_MEMORY_ENABLED:-false}"
export SCENE_OBJECT_WATCHDOG="${SCENE_OBJECT_WATCHDOG:-0}"
export SCENE_GRAPH_ENABLED="${SCENE_GRAPH_ENABLED:-false}"
export SCENE_PERCEPTION_WAIT_S="${SCENE_PERCEPTION_WAIT_S:-0}"
export SCENE_PROFILE="${SCENE_PROFILE:-lite}"
export SCENE_LOG_LEVEL="${SCENE_LOG_LEVEL:-INFO}"
export SCENE_GRAPH_CACHE_DIR="${SCENE_GRAPH_CACHE_DIR:-/home/nvidia/.robonix/scene/scene_graph/cache}"
export SCENE_ANNOTATIONS_DIR="${SCENE_ANNOTATIONS_DIR:-/home/nvidia/.robonix/scene/scene_annotations}"
mkdir -p "$SCENE_GRAPH_CACHE_DIR" "$SCENE_ANNOTATIONS_DIR"

# Keep the wrapper shell alive so rbnx does not mistake the Python process
# for an exited launcher.
/opt/robonix-scene/venv/bin/python -u -m scene_service.service
