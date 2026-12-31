"""Chase and perception gates: dynamically extended navigation, real modes, rules,
editor navigation, event audio and independent projects. Test native or PCK.
This does not measure rendered FPS or run WebAssembly in a real browser.
"""
import pathlib,re,shutil,subprocess,tempfile,zipfile,sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
GODOT=shutil.which("godot") or shutil.which("godot4")
PACK=ROOT/"web-runtime/index.pck"
TEST=ROOT/"tests"
FIX=ROOT/"fixtures"
mode=sys.argv[1] if len(sys.argv)>1 else "native"
if not GODOT or mode not in ("native","pck"):raise SystemExit("Godot 4.8 and native or pck required")
def run(arguments,expected=None,project=None,cwd=None):
    cmd=[GODOT,"--headless",*(["--path",str(project)] if project is not None else (["--main-pack",str(PACK)] if mode=="pck" else ["--path",str(ROOT)])),*map(str,arguments)]
    result=subprocess.run(cmd,cwd=cwd,text=True,capture_output=True,timeout=240)
    log=result.stdout+result.stderr
    print(log,flush=True)
    if result.returncode or re.search(r"(?m)^(SCRIPT ERROR|ERROR:|FAIL:)",log) or (expected and expected not in log):
        raise SystemExit("Failed: "+str(cmd)+" expected "+str(expected))
def standalone(archive,script,marker,temp,kind=None):
    dest=temp/("standalone-"+archive.stem)
    dest.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
        if kind in ("horror","action"):
            assert z.read("scripts/chase_navigation.gd")==(ROOT/"scripts/chase_navigation.gd").read_bytes()
            assert "scripts/horror_planner.gd" not in z.namelist()
        elif kind:
            assert "scripts/chase_navigation.gd" not in z.namelist()
        z.extractall(dest)
    shutil.copy(script,dest/"verify.gd")
    run(["--editor","--import","--quit"],project=dest,cwd=temp)
    args=["--script","verify.gd","--","standalone"]
    if kind:args.append(kind)
    run(args,marker,project=dest,cwd=temp)
with tempfile.TemporaryDirectory(prefix="hannes-r44-focused-") as name:
    temp=pathlib.Path(name)
    tools=temp/"mission-tools";tools.mkdir()
    run(["--script",TEST/"mission_tools_smoke.gd","--",FIX/"studio-neutral-anchors.zip",tools],"R80 MISSION TOOLS: 0 errors / 83 checks",cwd=temp)
    pins=temp/"missions";pins.mkdir()
    script=TEST/"mission_designer_smoke.gd"
    run(["--script",script,"--",FIX/"studio-neutral-anchors.zip",pins],"R72 MISSION DESIGNER: 0 errors / 78 checks",cwd=temp)
    for kind,count in [("horror",10),("action",12),("survival",8),("exploration",7)]:
        standalone(pins/(kind+".zip"),script,f"R72 MISSION DESIGNER: 0 errors / {count} checks",pins,kind)
    pins=temp/"anchors";pins.mkdir()
    script=TEST/"gameplay_anchors_smoke.gd"
    run(["--script",script,"--",FIX/"studio-neutral-anchors.zip",pins],"R71 GAMEPLAY ANCHORS: 0 errors / 59 checks",cwd=temp)
    for kind,count in [("horror",6),("action",5),("survival",2),("exploration",3)]:
        standalone(pins/(kind+".zip"),script,f"R71 GAMEPLAY ANCHORS: 0 errors / {count} checks",pins,kind)
    sound=temp/"enemy-audio";sound.mkdir()
    script=TEST/"enemy_audio_smoke.gd"
    run(["--script",script,"--",FIX/"studio-neutral-anchors.zip",ROOT/"hannes_audio/events/pickup.wav",sound],"R70 ENEMY AUDIO: 0 errors / 30 checks",cwd=temp)
    standalone(sound/"mix.zip",script,"R70 ENEMY AUDIO: 0 errors / 16 checks",sound)
    tracking=temp/"tracking";tracking.mkdir()
    script=TEST/"zombie_senses_smoke.gd"
    run(["--script",script,"--",FIX/"studio-neutral-anchors.zip",tracking],"R69 SENSES: 0 errors / 33 checks",cwd=temp)
    with zipfile.ZipFile(tracking/"tracking.zip") as z:
        assert z.read("scripts/action_mode.gd")==(ROOT/"scripts/action_mode.gd").read_bytes()
        assert b"Sight & Sound is active" in z.read("README.md")
    standalone(tracking/"tracking.zip",script,"R69 EXPORTED SENSES: 0 errors / 24 checks",tracking)
    chase=temp/"chase";chase.mkdir()
    script=TEST/"chase_navigation_smoke.gd"
    run(["--script",script,"--",FIX/"studio-neutral-anchors.zip",FIX/"studio-controlled-vegetation.zip",chase],"R44 CHASE NAVIGATION: 0 errors / 41 checks",cwd=temp)
    for kind in ("action","horror"):
        standalone(chase/(kind+".zip"),script,f"R44 STANDALONE {kind}: 0 errors / 12 checks",chase,kind)
    for kind,marker,portable in [
        ("horror","HORROR MODE: 0 errors / 41 checks","HORROR STANDALONE: 0 errors / 22 checks"),
        ("action","ACTION MODE: 0 errors / 46 checks","ACTION STANDALONE: 0 errors / 29 checks"),
    ]:
        script=TEST/(kind+"_mode_smoke.gd")
        archive=temp/(kind+".zip")
        run(["--script",script,"--",FIX/"studio-controlled-vegetation.zip",archive],marker,cwd=temp)
        # These older standalone test scripts take exactly one argument.
        with zipfile.ZipFile(archive) as z:
            assert z.read("scripts/chase_navigation.gd")==(ROOT/"scripts/chase_navigation.gd").read_bytes()
        standalone(archive,script,portable,temp)
    rules=temp/"rules";rules.mkdir()
    script=TEST/"game_mode_studio_smoke.gd"
    run(["--script",script,"--",FIX/"studio-controlled-vegetation.zip",rules,FIX/"studio-neutral-anchors.zip"],"GAME MODE STUDIO: 0 errors / 76 checks",cwd=temp)
    for kind,count in [("horror",7),("action",9),("survival",10),("exploration",7)]:
        standalone(rules/(kind+".zip"),script,f"RULES STANDALONE {kind}: 0 errors / {count} checks",rules,kind)
    run(["--script",TEST/"navigation_smoke.gd","--",FIX/"studio-controlled-vegetation.zip",FIX/"studio-neutral-anchors.zip",FIX/"studio-world.zip"],"R77 NAVIGATION: 0 errors / 56 checks",cwd=temp)
    audio=temp/"event-audio";audio.mkdir()
    script=TEST/"event_audio_smoke.gd"
    run(["--script",script,"--",FIX/"studio-controlled-vegetation.zip",FIX/"studio-neutral-anchors.zip",audio],"R37 EVENT AUDIO: 0 errors / 85 checks",cwd=temp)
    for kind in ("experiment","horror","action","survival","exploration"):
        standalone(audio/(kind+".zip"),script,f"R37 EVENT STANDALONE {kind}: 0 errors / 6 checks",audio,kind)
    if mode=="native":
        run(["--fixed-fps","60","--script",TEST/"vegetation_smoke.gd"],"VEGETATION SUMMARY 25/25 passed",cwd=temp)
        run(["--fixed-fps","60","--script",TEST/"glb_smoke.gd"],"GLB SUMMARY 63/63 passed",cwd=temp)
print("R44 FOCUSED "+mode.upper()+" QUALITY GATE: PASS",flush=True)
