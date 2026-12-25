# Changelog

All notable changes to this deployment packaging repository.

## [0.2.1] - 2026-12-25

Security reissue of the NX runtime image. Supersedes the withdrawn 0.2.0 artifact; do not deploy that build.

### Security
- Rebuilt the release as a single flattened root filesystem layer. Obsolete lower layers from the earlier packaging baseline, which contained maintainer metadata, are no longer part of the image.
- Replaced personal maintainer metadata in the deployment manifests and primitive package manifests with the generic project maintainer identity. Removed six obsolete manifest backup files from the delivered image.
- Verified the image filesystem against the live Pilot key and personal-metadata markers without embedding the key in the image. Runtime `.env` injection and the clean image environment are unchanged.

### Added
- Default **Scene** service on port `50107`: geometry tier with camera-less setup, 16 Scene capability contracts in Atlas, persistent `nx-scene` volume, and the client-visible workspace tab.
- Dynamic map binding: a cold start provisionally uses `default`, then adopts mapping's first named map (`aiit_27`) and restores its annotations without exposing provisional data. Client map-library Load switches the annotation partition and clears hold; later external switches remain protected by drift/hold semantics.
- Source overlay under `overlay/` for Scene, capability contracts, current primitive sources and deployment configuration; release provenance in `release/`.

### Changed
- `lynx_quadruped` uses the newer deployed upstream navigation-mode confirmation flow for posture, rotate and move.
- `lynx_fastlio` no longer contains the displacement guard that could latch on a multi-second gap and suppress `/fastlio/odom`; raw mapping still requires safe supervision during degradation.
- Image contents exclude crash dumps, transient sessions, PID/lock files, logs, active map working copies and deployment credentials. Saved maps and Scene data live in Docker named volumes.
- Release archive: `robonix-nx-minimal-v0.2.1-linux-arm64.tar.gz`; image ID `sha256:b82cdfff5bb3e061d8b7082c08231603108fee35dc9a8bce5e7543d1ee89bcd1`; image size `2,217,177,231` bytes; SHA256 is recorded in `release/IMAGE_METADATA.json` and alongside the downloadable archive.

### Verified
- Deployed on the Jetson Orin NX from the new image with preserved volumes: container healthy, zero restarts, all components ACTIVE.
- Loaded `aiit_27`; Scene adopted `localization / generation=1 / lifecycle` and restored the persisted `茶水间` region annotation. No motion command was issued.

### Known
- Acceptance covers clean container recreation, service health, saved-map loading and Scene annotation restore. It does not claim a full power-cycle test, Wi-Fi recovery or a new robot-motion test.
- Published Git objects and release assets were recreated from sanitized content. GitHub may temporarily retain old unreachable objects or cached archives; request object/archive removal from GitHub Support if immediate cache purging is required.

## [0.1.0] - 2026-12-23 (historical)

- First packaging of the verified Robonix NX minimal runtime for DeepRobotics Lynx S10 + Jetson Orin NX (`linux/arm64`).
- Camera-free manifest: `lynx_quadruped`, `lynx_lidar`, `lynx_fastlio`, `lynx_imu`, RTAB-Map mapping, Nav2 navigation, client gateway on `0.0.0.0:7870`.
- Offline export/build/save pipeline (`scripts/export-host-runtime.sh`, `build-image.sh`, `save-image.sh`) and host robot-LAN bootstrap script `scripts/setup-host-network.sh`.
- `scripts/deploy.sh` for SHA256-checked offline image load and `docker compose up -d --no-build`.
- `.env.example` placeholder configuration, named volumes for maps/scene/logs, container healthcheck and initial verification summary.
