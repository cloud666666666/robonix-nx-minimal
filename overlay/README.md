# v0.2.1 source overlay

This directory is the readable source snapshot of what was verified inside the NX runtime before `robonix-nx-minimal:v0.2.1` was built. Paths under `overlay/` mirror the payload locations as follows (the container keeps its own absolute paths; this tree is for review, diffing and future rebuilding, not a drop-in host directory):

| Repository path | Source inside the container image |
|---|---|
| `opt/robonix-scene/start_scene_lite.sh` | `/opt/robonix-scene/start_scene_lite.sh` |
| `console/scene-system/` | `/home/nvidia/.local/share/robonix-console/robonix/system/scene/` |
| `console/scene-capabilities/*.toml` | Atlas capability definitions for Scene |
| `deploy/start.sh`, `deploy/robonix_manifest.nx.yaml`, `deploy/config/` | `/home/nvidia/robot-deep_robotics-lynx_s10/` |
| `deploy/primitive-lynx_quadruped/` | `.../primitives/primitive-lynx_quadruped/` |
| `deploy/primitive-lynx_fastlio/` | `.../primitives/primitive-lynx_fastlio/` |
| `deploy/primitive-lynx_imu/` | `.../primitives/primitive-lynx_imu/` |
| `deploy/primitive-lynx_lidar/` | `.../primitives/primitive-lynx_lidar/` |

## What changed relative to upstream

- Scene base is upstream `syswonder/robonix` `c95ae5e0`. `console/scene-system/scene_service/service.py` adds (1) single-shot adoption of mapping's first named map when Scene's provisional binding is `default`, with annotation store rebind/restore and no leak from the provisional partition; (2) mode completion on the first lifecycle confirmation; and (3) fencing so a later out-of-band switch still holds instead of silently moving annotations. The accompanying test is `console/scene-system/tests/test_lifecycle_flush.py::test_default_boot_adopts_initial_map_only`.
- `console/scene-capabilities/` supplies the 16 Scene capability contracts to Atlas so Executor/Pilot can resolve them rather than reporting `unknown contract`.
- `opt/robonix-scene/start_scene_lite.sh` launches the slim Scene geometry tier from `/opt/robonix-scene` on port `50107`; the venv and native wheels are shipped only inside the image. `deploy/primitive-lynx_quadruped` is the newer upstream navigation-mode version; `lynx_fastlio` has the unsafe guard removed.
- Generated `rbnx-build/`, `__pycache__`, crash dumps, credentials, logs, active map databases and venv binaries are deliberately not tracked. They are present where needed in the released image; `release/RELEASE_v0.2.1.md` records the sanitized flattened image build. The checked-in manifests use the generic `Robonix Maintainers` identity; runtime images redact the additional generated manifests and omit obsolete backups.

## Runtime notes not in the image

- Saved maps and Scene annotations live in the `nx-maps` / `nx-scene` named volumes. A clean image starts a fresh RTAB-Map mapping session; open Scene's map library in the Robonix client and Load `aiit_27` (or another saved map), after which Scene adopts the lifecycle binding and restores that map's annotations. In the final image verification this took about 4.4 s and restored the saved region `茶水间` with binding `aiit_27 / localization / generation=1 / source=lifecycle`.
- Host Wi-Fi driver/firmware and USB mode-switch setup are outside the container image. The prior RTL8822CE vendor driver showed severe latency/loss; a replacement USB AIC8800 adapter was tested with manually built driver/firmware. Treat wireless as a management link only, and re-apply any host driver steps after a full board reinstall/reboot as appropriate.
- The modified watchdog probe is not installed by this repository; do not use the old periodic spectator (new ROS participants every 21 s) against this stack, because it was observed to trigger a DDS discovery storm and stall point-cloud delivery. Only install a fixed watchdog after reviewing the incident notes; gate is open only if it reuses a single long-lived participant.
- No real credentials are stored here. Pilot's `.env` is supplied at deployment time and ignored by Git.
