#!/usr/bin/env bash
# Load the offline image when needed, then start the Robonix NX container.
#
# Usage:
#   sudo ./scripts/deploy.sh [path/to/robonix-nx-minimal-linux-arm64.tar.gz]
#   ROBONIX_IMAGE=registry.example/team/robonix-nx-minimal:tag sudo -E ./scripts/deploy.sh
#
# If ROBONIX_IMAGE already exists locally (pulled or loaded), no archive is needed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${ROBONIX_IMAGE:-robonix-nx-minimal:local}"
ARCHIVE="${1:-$ROOT/artifacts/robonix-nx-minimal-linux-arm64.tar.gz}"

command -v docker >/dev/null || { echo "docker is required" >&2; exit 1; }
docker compose version >/dev/null 2>&1 || { echo "Docker Compose v2 (docker compose) is required" >&2; exit 1; }

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  [[ -f "$ARCHIVE" ]] || {
    echo "Image '$IMAGE' is not present and offline archive was not found:" >&2
    echo "  $ARCHIVE" >&2
    echo "Provide the archive path as the first argument or pull/tag the image first." >&2
    exit 1
  }
  echo "[deploy] verifying and loading $ARCHIVE"
  if [[ -f "$(dirname "$ARCHIVE")/SHA256SUMS" ]]; then
    (cd "$(dirname "$ARCHIVE")" && sha256sum -c SHA256SUMS)
  else
    echo "[deploy] warning: SHA256SUMS not found next to archive" >&2
  fi
  docker load -i "$ARCHIVE"
  docker image inspect "$IMAGE" >/dev/null 2>&1 || {
    echo "archive loaded, but expected image tag '$IMAGE' is still missing" >&2
    exit 1
  }
fi

if ! ip -4 -o addr show 2>/dev/null | awk '{print $4}' | grep -qx '10.21.33.100/24'; then
  echo "[deploy] warning: no interface currently has 10.21.33.100/24." >&2
  echo "[deploy] If the robot is attached, run: sudo ./scripts/setup-host-network.sh <wired-iface>" >&2
fi

export ROBONIX_IMAGE="$IMAGE"
echo "[deploy] starting $IMAGE with host networking"
docker compose -f "$ROOT/docker-compose.yaml" up -d --no-build
docker compose -f "$ROOT/docker-compose.yaml" ps
echo "[deploy] container is starting; first healthy status normally takes about 1-3 minutes."
echo "[deploy] follow logs : docker logs -f robonix-nx-minimal"
echo "[deploy] health check : curl -fsS http://127.0.0.1:7870/api/v1/health"