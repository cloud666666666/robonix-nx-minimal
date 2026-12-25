#!/usr/bin/env bash
set -euo pipefail

DEPLOY_DIR="$(cd "$(dirname "$0")" && pwd)"
MANIFEST="${ROBONIX_MANIFEST:-$DEPLOY_DIR/robonix_manifest.nx.yaml}"
# Export so stop.sh (called below and by the user later) tears down the SAME
# manifest this boot uses. Without this, stop.sh fell back to the generic
# robonix_manifest.yaml and could leave components/orphans behind.
export ROBONIX_MANIFEST="$MANIFEST"
LOG_DIR="$DEPLOY_DIR/logs"
mkdir -p "$LOG_DIR"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
export ROBONIX_DEPLOY_DIR="$DEPLOY_DIR"

if [[ -f "$DEPLOY_DIR/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$DEPLOY_DIR/.env"
  set +a
fi

# The mapping package's MAPPING_NATIVE_PYTHON is used by both build-time
# codegen and the runtime atlas_bridge. Codegen needs the managed codegen
# venv (rbnx hides the user site from its probe), while the bridge needs the
# host interpreter's MCP/FastMCP dependencies. The dispatcher picks the right
# interpreter for each invocation; an explicit env override still wins.
MAPPING_PYTHON_DISPATCHER="$DEPLOY_DIR/scripts/mapping-native-python"
if [[ -z "${MAPPING_NATIVE_PYTHON:-}" && -x "$MAPPING_PYTHON_DISPATCHER" ]]; then
  export MAPPING_NATIVE_PYTHON="$MAPPING_PYTHON_DISPATCHER"
fi

# Fast DDS transport profile from upstream: the Airy PointCloud2 is >512 KB,
# the default SHM segment fragments it over UDP and drops frames. Keep .env
# able to override. This is inherited by rbnx/soma and all ROS children.
if [[ -z "${FASTRTPS_DEFAULT_PROFILES_FILE:-}" && -f "$DEPLOY_DIR/config/fastdds_shm.xml" ]]; then
  export FASTRTPS_DEFAULT_PROFILES_FILE="$DEPLOY_DIR/config/fastdds_shm.xml"
fi

# Pilot 的部署级行为规则：抓取默认趴着、不要站起来（见 pilot_soul.md）。
# rbnx boot 会把它传给 robonix-pilot；pilot 在每个任务回合开始时读取。
# .env 里可以覆盖，没设时回落到 ~/.robonix/SOUL.md。
export ROBONIX_PILOT_SOUL="${ROBONIX_PILOT_SOUL:-$DEPLOY_DIR/pilot_soul.md}"

# The S10 publishes its native ROS 2 topics (drdds + nav_msgs) over the default
# RMW (Fast DDS). Unlike the Lite3 deploy (which pins rmw_zenoh_cpp and starts
# rmw_zenohd), we must NOT set RMW_IMPLEMENTATION here: a zenoh RMW would make
# the S10's topics invisible to this host. ROS_DOMAIN_ID is set in the manifest.
# The commented-out RMW lines in .env are intentionally left disabled.

[[ -f "/opt/ros/humble/setup.bash" ]] || {
  echo "missing /opt/ros/humble/setup.bash; install ROS 2 Humble" >&2
  exit 1
}
set +u
# shellcheck disable=SC1091
source /opt/ros/humble/setup.bash

set -u

command -v rbnx >/dev/null 2>&1 || {
  echo "rbnx not found; install Robonix and check PATH" >&2
  exit 1
}

# Return this deployment to a known clean state before boot (also reaps
# packages orphaned by an earlier partial bring-up).
"$DEPLOY_DIR/stop.sh"

# A failed boot can leave ROS children hung and orphaned /dev/shm/fastrtps_*
# segments; stop.sh only matches by cwd/cmdline and can miss them. Upstream
# helper cleans those before boot (best-effort; do not block startup on it).
if [[ -x "$DEPLOY_DIR/scripts/preboot_clean.sh" ]]; then
  "$DEPLOY_DIR/scripts/preboot_clean.sh" || true
fi

stack_started=0
BOOT_PID=""

cleanup() {
  local status=$?
  local pidfile="${ODOM_GUARD_PIDFILE:-$LOG_DIR/odom_guard.pid}"
  trap - EXIT INT TERM

  # Stop the odom guard before the stack (it is a plain ROS node, not part of
  # `rbnx boot`, so it does not participate in rbnx's own teardown).
  if [[ -n "${ODOM_GUARD_PID:-}" ]]; then
    kill "$ODOM_GUARD_PID" 2>/dev/null || true
    wait "$ODOM_GUARD_PID" 2>/dev/null || true
    # Only remove the pidfile if it still records OUR guard. A newer
    # `./start.sh` may already have replaced it with its own guard.
    if [[ -f "$pidfile" && "$(cat "$pidfile" 2>/dev/null || true)" == "$ODOM_GUARD_PID" ]]; then
      rm -f "$pidfile"
    fi
  fi

  # `rbnx boot` handles Ctrl-C itself: it tears the children down and removes
  # state.json. Calling `rbnx shutdown` again then just prints
  # "no boot state ... has `rbnx boot` been run from this manifest?".
  # Only run the explicit shutdown when a boot actually left state behind
  # (e.g. the boot process crashed) AND that state still belongs to OUR boot.
  # Without the ownership check, an older start.sh exiting after a newer
  # `./start.sh` has already written its own state.json would tear down the
  # new boot (its soma dies with SIGTERM and boot fails).
  if [[ "$stack_started" == "1" && -n "${BOOT_PID:-}" && -f "$DEPLOY_DIR/rbnx-boot/state.json" ]]; then
    local state_boot_pid
    state_boot_pid="$(python3 -c 'import json,sys
try:
    print(json.load(open(sys.argv[1], encoding="utf-8")).get("boot_pid", ""))
except Exception:
    pass' "$DEPLOY_DIR/rbnx-boot/state.json" 2>/dev/null || true)"
    if [[ "$state_boot_pid" == "$BOOT_PID" ]]; then
      rbnx shutdown -f "$MANIFEST" || true
    fi
  fi

  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ── odom safety gate ─────────────────────────────────────────────────────
# The nav2 service publishes its final velocity on /cmd_vel_service (see
# `velocity_output_topic` in the manifest); this node forwards it to /cmd_vel
# only while /odom is healthy, and stops the base + cancels the navigation
# goal when odom goes stale or jumps. Runs on the stack's ROS domain (read
# from the manifest). Failure is logged in logs/odom_guard.log; navigation
# then gets no velocity at all, which is fail-safe.
ODOM_GUARD_PIDFILE="$LOG_DIR/odom_guard.pid"
if [[ -f "$DEPLOY_DIR/config/odom_guard.yaml" ]]; then
  # A guard left over from a crashed previous run would keep zeroing /cmd_vel.
  if [[ -f "$ODOM_GUARD_PIDFILE" ]]; then
    stale_pid="$(cat "$ODOM_GUARD_PIDFILE" 2>/dev/null || true)"
    if [[ -n "$stale_pid" ]] && kill -0 "$stale_pid" 2>/dev/null; then
      echo "[start] killing stale odom guard pid=$stale_pid"
      kill "$stale_pid" 2>/dev/null || true
    fi
    rm -f "$ODOM_GUARD_PIDFILE"
  fi

  # Only deployments that run nav2 need the gate: without nav2 nothing publishes
  # /cmd_vel_service, and in a chassis-only deployment the always-on zero pump
  # would fight manual /cmd_vel driving.
  if python3 - "$MANIFEST" <<'PY'
import sys
import yaml
try:
    data = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    raise SystemExit(1)
services = data.get("service") or []
raise SystemExit(0 if any(s.get("name") == "nav2" for s in services) else 1)
PY
  then
    python3 "$DEPLOY_DIR/scripts/odom_guard.py" \
      --manifest "$MANIFEST" \
      --config "$DEPLOY_DIR/config/odom_guard.yaml" \
      >>"$LOG_DIR/odom_guard.log" 2>&1 &
    ODOM_GUARD_PID=$!
    echo "$ODOM_GUARD_PID" > "$ODOM_GUARD_PIDFILE"
    echo "[start] odom guard pid=$ODOM_GUARD_PID (log: $LOG_DIR/odom_guard.log)"
  else
    echo "[start] manifest has no nav2 service; odom guard not started"
  fi
else
  echo "[start] WARNING: config/odom_guard.yaml missing; odom guard disabled" >&2
fi

stack_started=1

# Upstream's optional inline-codegen skip switch. Normally unset, so boot
# rebuilds inline as before; keep the helper available for slow debug boots.
if [[ "${ROBONIX_SKIP_INLINE_BUILD:-0}" == "1" && -x "$DEPLOY_DIR/scripts/build_status.sh" ]]; then
  echo "[boot] ROBONIX_SKIP_INLINE_BUILD=1：跳过 inline codegen（已刷新构建标记）"
  bash "$DEPLOY_DIR/scripts/build_status.sh" --touch | sed -n '2,99p'
fi

# NOTE: the upstream 2026-12 nav extras (lynx_scan_nav / lio_cloud_merge /
# drive_direction) are intentionally NOT started here: they merge a second rear
# /airy_202 lidar which this standard S10 does not have. The deployment stays
# single-lidar (/airy_201) and keeps the local odom safety gate below.

# Run in the background and wait: cleanup needs our boot PID to tell whether
# rbnx-boot/state.json still belongs to this invocation (see above).
rbnx boot --no-update-check -f "$MANIFEST" "$@" &
BOOT_PID=$!
wait "$BOOT_PID"
