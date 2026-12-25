#!/usr/bin/env python3
"""Create the camera-free container manifest from the live NX deployment.

Keeps enabled mapping/navigation/gateway services and four hardware primitives;
removes Scene and accepts Pilot model settings from the environment at runtime
instead of baking credentials into the image.
"""
import os
import re
import sys
import yaml

src = os.path.abspath(sys.argv[1])
out = os.path.abspath(sys.argv[2])
with open(src, encoding="utf-8") as fh:
    d = yaml.safe_load(fh)

d.get("system", {}).pop("scene", None)
env = d.get("env", {})
for key in list(env):
    if any(x in key for x in ("SCENE_", "GRASP_DRY_RUN", "SPEECH_BACKEND")):
        env.pop(key)
for key in ("ROBONIX_SCENE_FORCE", "ROBONIX_SCENE_PLATFORM", "ROBONIX_SCENE_ROS_DISTRO", "SCENE_NATIVE_PYTHON"):
    env.pop(key, None)

pilot = d["system"]["pilot"]
pilot["vlm"]["api_key"] = "${VLM_API_KEY}"
pilot["vlm"]["upstream"] = "${VLM_BASE_URL}"
pilot["vlm"]["model"] = "${VLM_MODEL}"

d["primitive"] = [p for p in d.get("primitive", []) if p.get("name") in {"lynx_quadruped", "lynx_lidar", "lynx_fastlio", "lynx_imu"}]
assert [p["name"] for p in d["primitive"]] == ["lynx_quadruped", "lynx_lidar", "lynx_fastlio", "lynx_imu"]
assert [s["name"] for s in d["service"]] == ["mapping", "nav2", "client_gateway"]
assert "scene" not in d["system"]

def check(x, path=""):
    if isinstance(x, dict):
        for k, v in x.items():
            if re.search(r"api[_-]?key|secret|password|credential", k, re.I) or k.lower() == "token":
                assert isinstance(v, str) and v.startswith("${") and v.endswith("}"), path + "." + k
            check(v, path + "." + k)
    elif isinstance(x, list):
        for i, v in enumerate(x):
            check(v, path + "[%d]" % i)

check(d)
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "w", encoding="utf-8") as fh:
    yaml.safe_dump(d, fh, allow_unicode=True, sort_keys=False, default_flow_style=False)
os.chmod(out, 0o644)
print("wrote", out, "bytes", os.path.getsize(out))
