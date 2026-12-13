#!/usr/bin/env python3
"""Apply the best mode to the ASUS XG32UCWMG after flipping its Dual Mode.

The monitor's Dual Mode (4K@240 <-> 1080p@480) is switched on the monitor
itself (OSD / hotkey); that swaps the EDID mode list. niri only knows the one
mode pinned in cfg/outputs.kdl, so after a flip run this to pick the highest
refresh rate at the largest resolution currently offered, plus a fitting scale.
"""
import json
import subprocess

MODEL = "XG32UCWMG"
SCALE = {2160: "1.25", 1080: "1"}  # by mode height; others keep niri's scale


def niri(*args):
    return subprocess.run(["niri", "msg", *args], check=True,
                          capture_output=True, text=True).stdout


outputs = json.loads(niri("--json", "outputs"))
for name, out in outputs.items():
    if MODEL not in (out.get("model") or "") or not out.get("modes"):
        continue
    best = max(out["modes"],
               key=lambda m: (m["width"] * m["height"], m["refresh_rate"]))
    # A 1080p@480 mode beats 4K only when the 4K modes are gone, i.e. the
    # monitor is in its 1080p half — exactly what we want.
    mode = f'{best["width"]}x{best["height"]}@{best["refresh_rate"] / 1000:.3f}'
    niri("output", name, "mode", mode)
    if best["height"] in SCALE:
        niri("output", name, "scale", SCALE[best["height"]])
    try:  # optional: libnotify isn't necessarily installed
        subprocess.run(["notify-send", "Monitor", f"{name}: {mode}"], check=False)
    except FileNotFoundError:
        print(f"{name}: {mode}")
