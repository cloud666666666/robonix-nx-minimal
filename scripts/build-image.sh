#!/usr/bin/env bash
# Build the arm64 Robonix NX minimal image from the staged runtime/ context.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${ROBONIX_IMAGE:-robonix-nx-minimal:local}"
test -f "$DIR/runtime/home/nvidia/.cargo/bin/rbnx" || { echo "runtime/ not staged; run scripts/export-host-runtime.sh first" >&2; exit 1; }
# The NVIDIA docker.io package on this NX image has no buildx plugin. The
# classic builder handles this Dockerfile fine; use it when buildx is absent.
if ! docker buildx version >/dev/null 2>&1; then
  export DOCKER_BUILDKIT=0
fi
docker build --platform "${DOCKER_PLATFORM:-linux/arm64}" -t "$IMAGE" "$@" "$DIR"
echo "Built $IMAGE"
docker image inspect "$IMAGE" --format 'image={{.Id}} size={{.Size}} arch={{.Architecture}}'
