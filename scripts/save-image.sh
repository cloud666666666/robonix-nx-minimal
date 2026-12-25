#!/usr/bin/env bash
# Save a compressed offline-transfer archive + SHA256SUMS for the built image.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${ROBONIX_IMAGE:-robonix-nx-minimal:local}"
OUT="${1:-$DIR/artifacts}"
mkdir -p "$OUT"
TAR="$OUT/robonix-nx-minimal-linux-arm64.tar.gz"
docker save "$IMAGE" | gzip -1 > "$TAR.tmp"
mv "$TAR.tmp" "$TAR"
( cd "$OUT" && sha256sum "$(basename "$TAR")" > SHA256SUMS )
ls -lh "$TAR" "$OUT/SHA256SUMS"
cat "$OUT/SHA256SUMS"
