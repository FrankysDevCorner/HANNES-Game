"""R46 focused tests for native Godot or the exact shipped resource pack.
Test caches are isolated; no browsing or GPU performance claim is made.
"""
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
godot = shutil.which("godot") or shutil.which("godot4")
mode = sys.argv[1] if len(sys.argv) > 1 else "native"
if not godot or mode not in ("native", "pck"):
    raise SystemExit("Godot 4.8 and native or pck required")
fixtures = root / "fixtures"
vegetation = fixtures / "studio-controlled-vegetation.zip"
anchors = fixtures / "studio-neutral-anchors.zip"
with tempfile.TemporaryDirectory(prefix="hannes-r46-quality-") as name:
    temp = pathlib.Path(name)
    jobs = [
        ("starter_world_smoke", [fixtures], "R46 STARTER WORLD: 21/21 passed"),
        ("saved_world_smoke", [fixtures], "R45 SAVED WORLDS: 23/23 passed"),
        ("footsteps_smoke", [vegetation, anchors, "{out}"], "R36 FOOTSTEPS: 0 errors / 57 checks"),
        ("navigation_smoke", [vegetation, anchors, fixtures/"studio-world.zip"], "R77 NAVIGATION: 0 errors / 56 checks"),
        ("studio_layout_r31", [fixtures], "R31 STUDIO LAYOUT: 0 errors / 6 checks"),
        ("asset_packs_smoke", [fixtures, "{out}/pack.zip"], "ASSET PACKS SUMMARY 22/22 passed"),
        ("horror_mode_smoke", [vegetation, "{out}/horror.zip"], "HORROR MODE: 0 errors / 41 checks"),
        ("action_mode_smoke", [vegetation, "{out}/action.zip"], "ACTION MODE: 0 errors / 46 checks"),
        ("audio_studio_smoke", [vegetation, "{out}", anchors], "R34 AUDIO STUDIO: 0 errors / 78 checks"),
        ("stylized_forest_smoke", [vegetation, "{out}/forest.zip"], "STYLIZED FOREST: 0 errors"),
    ]
    for script, args, marker in jobs:
        work = temp / script
        work.mkdir()
        env = os.environ.copy()
        env["XDG_DATA_HOME"] = str(work / "data")
        env["APPDATA"] = str(work / "data")  # Windows Godot user directory
        cmd = [godot, "--headless"]
        cmd += ["--path", str(root)] if mode == "native" else ["--main-pack", str(root/"web-runtime/index.pck")]
        cmd += ["--script", str(root/"tests"/(script+".gd")), "--"]
        cmd += [str(x).replace("{out}",str(work)) for x in args]
        result = subprocess.run(cmd, cwd=work, env=env, text=True, capture_output=True, timeout=180)
        log = result.stdout + result.stderr
        print(log, flush=True)
        if result.returncode or re.search(r"(?m)^(?:ERROR:|SCRIPT ERROR:|FAIL:)",log) or marker not in log:
            raise SystemExit("Failed: "+script)
    print("R46 FIRST PLAY QUALITY: 339 numbered checks + legacy stylized forest, "+mode)
