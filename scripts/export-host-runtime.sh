#!/usr/bin/env bash
# Snapshot the already-built NX runtime into container/nx-minimal/runtime/.
# Run ON the Jetson NX as the `nvidia` user after the native stack was verified.
# This copies binaries and runtime data only: no .env, no git history, no logs,
# no ML/CUDA site-packages, no Scene runtime and no old map/trajectory DBs.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
B="$(cd "$SCRIPT_DIR/.." && pwd)"
# Host deployment to snapshot. Defaults to the standard NX checkout; override
# this when building the container from a clone kept in another directory.
HOST_DEPLOY_DIR="${ROBONIX_HOST_DEPLOY_DIR:-$HOME/robot-deep_robotics-lynx_s10}"
[[ -d "$HOST_DEPLOY_DIR" ]] || { echo "host deployment not found: $HOST_DEPLOY_DIR (set ROBONIX_HOST_DEPLOY_DIR)" >&2; exit 1; }
D="$(cd "$HOST_DEPLOY_DIR" && pwd)"
RT="$B/runtime"
R="$HOME/.local/share/robonix-console/robonix"
log() { printf '[export %s] %s\n' "$(date +%H:%M:%S)" "$*"; }

test -x "$HOME/.cargo/bin/rbnx" || { echo "missing rbnx" >&2; exit 1; }
test -x "$R/target/release/robonix-atlas" || { echo "missing built framework binaries" >&2; exit 1; }
rm -rf "$RT"
mkdir -p "$B/config" "$RT/home/nvidia/.cargo/bin" "$RT/home/nvidia/.local/share/robonix-console" \
  "$RT/home/nvidia/.robonix" "$RT/home/nvidia/.local/lib/python3.10/site-packages" \
  "$RT/home/nvidia/robot-deep_robotics-lynx_s10/rbnx-boot/cache" \
  "$RT/home/nvidia/ros2_ws/drdds_humble_ws" "$RT/home/nvidia/rslidar_ws" "$RT/home/nvidia/fastlio_ws" \
  "$RT/opt/ros" "$RT/usr/local/lib/python3.10"

log '1/7 framework, rbnx CLI and installed framework runtime'
rsync -a --exclude='.git' --exclude='target' --exclude='system/scene' --exclude='*.log' "$R"/ "$RT/home/nvidia/.local/share/robonix-console/robonix"/
cp -a "$HOME/.cargo/bin/rbnx" "$RT/home/nvidia/.cargo/bin/rbnx"
mkdir -p "$RT/home/nvidia/.local/share/robonix-console/robonix/target/release"
for n in rbnx robonix-atlas robonix-chronos robonix-codegen robonix-executor robonix-keystone robonix-liaison robonix-pilot robonix-soma robonix-vitals; do
  cp -a "$R/target/release/$n" "$RT/home/nvidia/.local/share/robonix-console/robonix/target/release/"
  # rbnx boot resolves the system binaries through PATH (~/.cargo/bin).
  # Keep one physical copy under target/release and expose the others as
  # relative symlinks so the image does not carry ~130 MB of duplicates.
  if [[ "$n" != rbnx ]]; then
    ln -sfn "../../.local/share/robonix-console/robonix/target/release/$n" "$RT/home/nvidia/.cargo/bin/$n"
  fi
done

log '2/7 robonix config, codegen venv and package registry'
cp -a "$HOME/.robonix/config.yaml" "$HOME/.robonix/chat.yaml" "$RT/home/nvidia/.robonix/"
rsync -a "$HOME/.robonix/packages" "$RT/home/nvidia/.robonix/"
rsync -a "$HOME/.robonix/codegen-venv" "$RT/home/nvidia/.robonix/"
mkdir -p "$RT/home/nvidia/.robonix/maps" "$RT/home/nvidia/.robonix/scene"
ln -sfn /home/nvidia/robot-deep_robotics-lynx_s10/pilot_soul.md "$RT/home/nvidia/.robonix/SOUL.md"

log '3/7 ROS Humble and native overlays (drdds, rslidar, FAST-LIO)'
rsync -a /opt/ros/humble "$RT/opt/ros/"
# These colcon workspaces were built with --symlink-install: install/ contains
# absolute symlinks into build/ and src/. Keep those trees (minus VCS, docs
# and solver logs) so the links resolve inside the container.
rsync -a "$HOME/ros2_ws/drdds_humble_ws/install" "$RT/home/nvidia/ros2_ws/drdds_humble_ws/"
rsync -a --exclude='.git' --exclude='log' --exclude='Log' --exclude='doc' "$HOME/rslidar_ws"/ "$RT/home/nvidia/rslidar_ws/"
rsync -a --exclude='.git' --exclude='log' --exclude='Log' --exclude='doc' "$HOME/fastlio_ws"/ "$RT/home/nvidia/fastlio_ws/"

log '4/7 deployment scripts, four primitives, sensor configs (secrets excluded)'
rsync -a --exclude='.git' --exclude='.env' --exclude='.env.*' --exclude='Log' --exclude='logs' \
  --exclude='artifacts' --exclude='.cache' --exclude='__pycache__' --exclude='*.pyc' --exclude='rbnx-boot' \
  --exclude='container' "$D"/ "$RT/home/nvidia/robot-deep_robotics-lynx_s10"/

log '5/7 built mapping/navigation caches (old map/trajectory/log data stripped)'
C="$D/rbnx-boot/cache"
rsync -a --exclude='.git' --exclude='rbnx-build/runtime/*.db*' --exclude='rbnx-build/logs' --exclude='rbnx-build/data/logs' \
  --exclude='__pycache__' --exclude='*.pyc' "$C/service-map-rbnx" "$RT/home/nvidia/robot-deep_robotics-lynx_s10/rbnx-boot/cache/"
mkdir -p "$RT/home/nvidia/robot-deep_robotics-lynx_s10/rbnx-boot/cache/service-map-rbnx/rbnx-build/runtime"
rsync -a --exclude='.git' --exclude='rbnx-build/data/trajectories' --exclude='rbnx-build/logs' --exclude='rbnx-build/data/logs' \
  --exclude='__pycache__' --exclude='*.pyc' "$C/service-navigation-rbnx" "$RT/home/nvidia/robot-deep_robotics-lynx_s10/rbnx-boot/cache/"
mkdir -p "$RT/home/nvidia/robot-deep_robotics-lynx_s10/rbnx-boot/cache/service-navigation-rbnx/rbnx-build/data/trajectories"

log '6/7 curated host Python runtime packages (no CUDA/ML blobs)'
# Leading slash anchors each match to the site-packages root: we drop the
# heavyweight top-level distributions only, never same-named submodules inside
# packages we keep (e.g. pydantic_settings/.../providers/yaml.py).
EXCLUDES=(/nvidia\* /triton\* /pyarrow\* /open3d\* /scipy\* /transformers\* /opencv\* /cv2\* /plotly\* /dash\* /sympy\* /timm\* /tokenizers\*
  /hf_xet\* /faiss\* /cuda\* /openai\* /torch\* /torchvision\* /torchaudio\* /onnxruntime\* /tensorrt\* /tensorflow\*
  /keras\* /jax\* /jaxlib\* /pandas\* /matplotlib\* /mpl_toolkits\* /contourpy\* /kiwisolver\* /pyparsing\* /fontTools\* /cycler\*
  /dateutil\* /pytz\* /tzdata\* /narwhals\* /gradio\* /altair\* /pydeck\* /streamlit\* /seaborn\* /sklearn\* /skimage\* /numba\*
  /llvmlite\* /pymilvus\* /grpc_tools\* /grpcio_tools\* /setuptools\* /pip\* /pkg_resources\* /wheel\* /Cython\* /yaml\*
  __pycache__ \*.pyc)
RS=()
for pat in "${EXCLUDES[@]}"; do RS+=(--exclude="$pat"); done
rsync -a "${RS[@]}" "$HOME/.local/lib/python3.10/site-packages"/ "$RT/home/nvidia/.local/lib/python3.10/site-packages"/

log '7/7 prune tests/docs/logs/caches and sanitize container manifest'
# Keep target/release: rbnx resolves the framework system binaries (atlas,
# chronos, soma, executor, pilot, ...) from that directory at boot.
for rel in .git docs images examples testing services/client_gateway/tests services/client_gateway/logs services/client_gateway/rbnx-build/logs services/client_gateway/rbnx-build/proto-staging; do rm -rf "$RT/home/nvidia/.local/share/robonix-console/robonix/$rel"; done
# The target tree only needs the copied release executables.
find "$RT/home/nvidia/.local/share/robonix-console/robonix/target" -mindepth 1 -maxdepth 1 ! -name release -exec rm -rf {} +
find "$RT/home/nvidia/.local/share/robonix-console/robonix" "$RT/home/nvidia/robot-deep_robotics-lynx_s10" -type d \( -name '__pycache__' -o -name '.pytest_cache' -o -name '.mypy_cache' \) -prune -exec rm -rf {} + 2>/dev/null || true
find "$RT/home/nvidia/.local/share/robonix-console/robonix" "$RT/home/nvidia/robot-deep_robotics-lynx_s10" -type f -name '*.log' -delete 2>/dev/null || true
python3 "$SCRIPT_DIR/make-container-manifest.py" "$D/robonix_manifest.nx.yaml" "$B/config/robonix_manifest.nx.yaml"
cp -a "$B/config/robonix_manifest.nx.yaml" "$RT/home/nvidia/robot-deep_robotics-lynx_s10/robonix_manifest.nx.yaml"
rm -f "$RT/home/nvidia/robot-deep_robotics-lynx_s10/config"/*.bak
find "$RT/home/nvidia/robot-deep_robotics-lynx_s10/primitives" -mindepth 1 -maxdepth 1 -type d ! -name 'primitive-lynx_quadruped' ! -name 'primitive-lynx_lidar' ! -name 'primitive-lynx_fastlio' ! -name 'primitive-lynx_imu' -exec rm -rf {} +
# Keep only the two expected built cache directories.
find "$RT/home/nvidia/robot-deep_robotics-lynx_s10/rbnx-boot/cache" -mindepth 1 -maxdepth 1 -type d ! -name 'service-map-rbnx' ! -name 'service-navigation-rbnx' -exec rm -rf {} +
# The host ROS prefix also has the optional Orbbec driver installed. This runtime
# profile intentionally excludes the camera stack: strip its driver, messages,
# libraries, headers and ament index entries from the staged snapshot.
log 'pruning Orbbec camera packages from the staged runtime'
python3 - "$RT" <<'PY'
import os, shutil, sys
rt = sys.argv[1]
removed = []
for root, dirs, files in os.walk(rt, topdown=True):
    for d in list(dirs):
        if 'orbbec' in d.lower() or 'obsensor' in d.lower():
            p = os.path.join(root, d)
            if os.path.islink(p):
                os.unlink(p)
            else:
                shutil.rmtree(p)
            removed.append(os.path.relpath(p, rt))
            dirs.remove(d)
    for f in list(files):
        if 'orbbec' in f.lower() or 'obsensor' in f.lower():
            p = os.path.join(root, f)
            if os.path.lexists(p):
                os.unlink(p)
                removed.append(os.path.relpath(p, rt))
print('pruned_orbbec_entries=', len(removed))
PY
log 'verify no env file or literal pilot key is present in staged deployment'
test ! -e "$RT/home/nvidia/robot-deep_robotics-lynx_s10/.env"
grep -q 'api_key: ${VLM_API_KEY}' "$RT/home/nvidia/robot-deep_robotics-lynx_s10/robonix_manifest.nx.yaml"
log "done; runtime size: $(du -sh "$RT" | cut -f1)"
