"""R42 focused gate for terrain height, previous scaling, physics, water,
grounding, editor navigation and renderer calibration (native and Web pack).
No claim of real browser or GPU timing. Full historical gates remain available.
"""
import pathlib,re,shutil,subprocess,tempfile,zipfile,sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
GODOT=shutil.which("godot") or shutil.which("godot4")
PACK=ROOT/"web-runtime/index.pck"
TEST=ROOT/"tests"
FIX=ROOT/"fixtures"
if not GODOT: raise SystemExit("Godot 4.8 required")
mode=sys.argv[1] if len(sys.argv)>1 else "native"
if mode not in ["native","pck"]: raise SystemExit("native or pck")
def run(arguments,expected=None,project=None,cwd=None):
    cmd=[GODOT,"--headless",*(["--path",str(project)] if project is not None else (["--main-pack",str(PACK)] if mode=="pck" else ["--path",str(ROOT)])),*map(str,arguments)]
    result=subprocess.run(cmd,cwd=cwd,text=True,capture_output=True,timeout=180)
    log=result.stdout+result.stderr
    print(log,flush=True)
    if result.returncode or re.search(r"(?m)^(SCRIPT ERROR|ERROR:|FAIL:)",log) or (expected and expected not in log):
        raise SystemExit("Failed: "+str(cmd)+" expected "+str(expected))
with tempfile.TemporaryDirectory(prefix="hannes-r42-focused-") as name:
    temp=pathlib.Path(name)
    for script,fixtures,marker,portable in [
        ("world_height_smoke.gd",["studio-controlled-vegetation.zip","studio-neutral-anchors.zip"],"R42 WORLD HEIGHT: 0 errors / 37 checks","R42 STANDALONE: 0 errors / 6 checks"),
        ("world_scale_smoke.gd",["studio-controlled-vegetation.zip","studio-neutral-anchors.zip"],"R41 WORLD SIZE: 0 errors / 29 checks","R41 STANDALONE: 0 errors / 3 checks"),
        ("auto_performance_smoke.gd",["studio-grounding-slope.zip"],"R40 AUTO PERFORMANCE: 0 errors / 33 checks","R40 STANDALONE: 0 errors / 2 checks"),
        ("vegetation_grounding_smoke.gd",["studio-grounding-slope.zip"],"R39 GROUNDING: 0 errors / 22 checks","R39 STANDALONE: 0 errors / 3 checks"),
    ]:
        archive=temp/(script+".zip")
        run(["--script",TEST/script,"--",*[FIX/f for f in fixtures],archive],marker,cwd=temp)
        standalone=temp/script
        standalone.mkdir()
        with zipfile.ZipFile(archive) as z:
            assert z.testzip() is None and "scripts/world_scale.gd" not in z.namelist()
            z.extractall(standalone)
        shutil.copy(TEST/script,standalone/"verify.gd")
        run(["--editor","--import","--quit"],project=standalone,cwd=temp)
        run(["--script","verify.gd","--","standalone"],portable,project=standalone,cwd=temp)
    run(["--script",TEST/"navigation_smoke.gd","--",FIX/"studio-controlled-vegetation.zip",FIX/"studio-neutral-anchors.zip",FIX/"studio-world.zip"],"R31 NAVIGATION: 0 errors / 45 checks",cwd=temp)
    # Shared walker fall-limit change also exercises real locomotion/audio.
    for script,marker,modes,checks in [
        ("footsteps_smoke.gd","R36 FOOTSTEPS: 0 errors / 57 checks",("experiment","horror"),7),
        ("event_audio_smoke.gd","R37 EVENT AUDIO: 0 errors / 82 checks",("experiment","horror","action","survival","exploration"),6),
    ]:
        exports=temp/(script+"-exports")
        exports.mkdir()
        run(["--script",TEST/script,"--",FIX/"studio-controlled-vegetation.zip",FIX/"studio-neutral-anchors.zip",exports],marker,cwd=temp)
        for exported_mode in modes:
            standalone=exports/exported_mode
            standalone.mkdir()
            with zipfile.ZipFile(exports/(exported_mode+".zip")) as z:
                assert z.read("scripts/walker.gd")==(ROOT/"scripts/walker.gd").read_bytes()
                z.extractall(standalone)
            shutil.copy(TEST/script,standalone/"verify.gd")
            run(["--editor","--import","--quit"],project=standalone,cwd=temp)
            prefix="R36 FOOTSTEPS" if script=="footsteps_smoke.gd" else "R37 EVENT"
            run(["--script","verify.gd","--","standalone",exported_mode],f"{prefix} STANDALONE {exported_mode}: 0 errors / {checks} checks",project=standalone,cwd=temp)
    if mode=="native":
        for script,marker in [
            ("glb_smoke.gd","GLB SUMMARY 63/63 passed"),
            ("water_smoke.gd","WATER SUMMARY 18/18 passed"),
            ("water_body_smoke.gd","LAKES SUMMARY 20/20 passed"),
        ]:
            run(["--fixed-fps","60","--script",TEST/script],marker,cwd=temp)
print("R42 FOCUSED "+mode.upper()+" QUALITY GATE: PASS",flush=True)
