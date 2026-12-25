# v0.2.1 sanitized image — release record

Date: 2026-12-25 (Asia/Shanghai). Target: NVIDIA Jetson Orin NX, `linux/arm64`.

## Why this reissue exists

The earlier v0.2.0 preview image and release assets are withdrawn. Its imported runtime layer and an older packaging baseline contained personal maintainer metadata in generated manifests and obsolete manifest backups. Git history and release binaries therefore had to be replaced, not only edited in the working tree.

## Build performed on the NX

1. Started an isolated staging container from the previously verified image with a clean image environment (no runtime `.env`).
2. Replaced personal maintainer metadata in 10 files under `/home/nvidia/robot-deep_robotics-lynx_s10` with `Robonix Maintainers <maintainers@robonix.invalid>`, and removed 6 obsolete `robonix_manifest.nx.yaml.bak-*` files.
3. Removed the temporary sanitizer script from the staging filesystem, then ran `docker export` and compressed the flattened filesystem. Importing that filesystem produces a one-layer image, so obsolete baseline layers are not inherited.
4. Reapplied the original runtime configuration via `docker import --change`: user `1000:1000`, workdir `/home/nvidia/robot-deep_robotics-lynx_s10`, entrypoint `/usr/local/bin/nx-minimal-entrypoint`, exposed TCP ports `50051 50107 7870 8091`, stop signal `SIGINT`, the original 30-second healthcheck, the five clean environment variables, and the original base label. The imported config matched the original functional config field-for-field.
5. Promoted the sanitized image to tags `robonix-nx-minimal:v0.2.1` and `robonix-nx-minimal:local`, recreated the NX container with the existing named volumes, and loaded the saved map through mapping's API for verification.
6. Exported both tags with `docker save ... | gzip -1` to the release archive and recorded its SHA256 in `IMAGE_METADATA.json` and the accompanying `.sha256` download.

## Verification and checks

- Image: one root filesystem layer, ID `sha256:b82cdfff5bb3e061d8b7082c08231603108fee35dc9a8bce5e7543d1ee89bcd1`, size `2,217,177,231` bytes.
- Archive: `750,247,013` bytes, gzip integrity passed, downloaded copy hash checked against the NX checksum.
- Filesystem read-only scan: 50,020 files / 1,276,081,277 bytes inspected; zero hits for the live Pilot key compared in-process, zero hits for personal-metadata markers, zero generic `sk-...` candidates, no unexpected `.env` files, and `/tmp` empty in the delivered image.
- NX deployment: container healthy, restart count 0, Gateway and Scene returned HTTP 200, all application components ACTIVE. Mapping load returned `ok=true`; Scene adopted `aiit_27` with mode `localization`, generation 1, source `lifecycle`, and restored persisted region `茶水间` (`anno.ee208c06`, not stale).
- No robot motion command was issued for this acceptance.

## Publication hygiene

- The public Git history is replaced with a sanitized root commit and a new release; the old release assets and tag are removed. Old Git objects or cached archives may persist temporarily on GitHub after the update; contact GitHub Support for an immediate purge if required.
- Rewriting artifacts does not revoke a key that was ever exposed outside its intended runtime. Rotate the Pilot `VLM_API_KEY` in the model provider and replace the NX `.env` value if it was shared or displayed.
- The release archive is intentionally stored as a Release asset, not as a regular Git object. Deployment credentials stay only in the NX host `.env` and are injected at runtime.
