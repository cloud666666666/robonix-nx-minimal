#!/usr/bin/env bash
# Container entrypoint for the camera-free NX stack.
# Secrets and model endpoints are supplied at run time (not baked into image).
set -euo pipefail

export HOME="${HOME:-/home/nvidia}"
export PATH="/home/nvidia/.local/bin:/home/nvidia/.cargo/bin:${PATH}"
export LANG="${LANG:-C.UTF-8}"
export LC_ALL="${LC_ALL:-C.UTF-8}"
export PYTHONDONTWRITEBYTECODE=1

# Pilot (LLM) configuration. Defaults are harmless placeholders so that the
# mapping/navigation stack can boot offline without a configured model.
export VLM_BASE_URL="${VLM_BASE_URL:-http://127.0.0.1:1/v1}"
export VLM_API_KEY="${VLM_API_KEY:-not-configured}"
export VLM_MODEL="${VLM_MODEL:-not-configured}"

DEPLOY_DIR="/home/nvidia/robot-deep_robotics-lynx_s10"
export ROBONIX_MANIFEST="${ROBONIX_MANIFEST:-$DEPLOY_DIR/robonix_manifest.nx.yaml}"

mkdir -p "$DEPLOY_DIR/logs" "$HOME/.robonix/maps" "$HOME/.robonix/scene"
cd "$DEPLOY_DIR"

# Keep this PID as the main container process: start.sh execs rbnx and stays
# in the foreground; SIGINT/SIGTERM are handled by start.sh's shutdown trap.
exec ./start.sh "$@"
