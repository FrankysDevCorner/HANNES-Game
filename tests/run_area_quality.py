"""R43 focused gate for area-aware vegetation, world scaling, grounding and renderer parity (native and Web pack).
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
    result=subprocess.run(cmd,cwd=cwd,text=True,capture_output=True,timeout=300)
    log=result.stdout+result.stderr
    print(log,flush=True)
    if result.returncode or re.search(r"(?m)^(SCRIPT ERROR|ERROR:|FAIL:)",log) or (expected and expected not in log):
        raise SystemExit("Failed: "+str(cmd)+" expected "+str(expected))
with tempfile.TemporaryDirectory(prefix="hannes-r43-focused-") as name:
    temp=pathlib.Path(name)
    for script,fixtures,marker,portable in [
        ("vegetation_area_smoke.gd",["studio-controlled-vegetation.zip"],"R43 VEGETATION AREA: 0 errors / 28 checks","R43 STANDALONE: 0 errors / 3 checks"),
        ("vegetation_overlap_smoke.gd",["studio-two-vegetation-separate.zip","studio-two-vegetation-overlap.zip"],"VEGETATION OVERLAP: 0 errors / 36 checks","VEGETATION OVERLAP STANDALONE: 0 errors / 7 checks"),
        ("vegetation_instancing_smoke.gd",["studio-two-vegetation-overlap.zip"],"VEGETATION INSTANCING: 0 errors / 83 checks","VEGETATION INSTANCING STANDALONE: 0 errors / 15 checks"),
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
            assert z.testzip() is None and "scripts/world_scale.gd" not in z.namelist() and "scripts/vegetation_layout.gd" not in z.namelist()
            z.extractall(standalone)
        shutil.copy(TEST/script,standalone/"verify.gd")
        run(["--editor","--import","--quit"],project=standalone,cwd=temp)
        run(["--script","verify.gd","--","standalone"],portable,project=standalone,cwd=temp)
print("R43 FOCUSED "+mode.upper()+" QUALITY GATE: PASS",flush=True)
