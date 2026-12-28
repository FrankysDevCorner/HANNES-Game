"""R54: export actual Studio fixtures and run all six exported projects in isolation.
Usage: python tools/verify_portable_projects.py [web-runtime/index.pck]
No browser/GPU rendering claim: when a PCK is supplied we execute that exact
resource pack with the native Godot executable.
"""
import json
import os
import pathlib
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile

ROOT=pathlib.Path(__file__).resolve().parents[1]
GODOT=shutil.which("godot") or shutil.which("godot4")
if not GODOT or len(sys.argv)>2:
    raise SystemExit(__doc__)
PACK=pathlib.Path(sys.argv[1]).resolve(strict=True) if len(sys.argv)==2 else None

def run(args,cwd,home,marker=None):
    env={**os.environ,"XDG_DATA_HOME":str(home)}
    result=subprocess.run([GODOT,"--headless",*map(str,args)],cwd=cwd,env=env,capture_output=True,text=True,timeout=240)
    log=result.stdout+result.stderr
    print(log,flush=True)
    if result.returncode or re.search(r"(?m)^(?:SCRIPT ERROR|ERROR):",log) or marker and marker not in log:
        raise SystemExit("Portable project verification failed")

def name_from_fixture(path):
    with zipfile.ZipFile(path) as archive:
        return json.loads(archive.read("world.json"))["name"]

with tempfile.TemporaryDirectory(prefix="hannes-portable-") as dirname:
    tmp=pathlib.Path(dirname)
    fixtures=[ROOT/"fixtures/studio-chunk-textures.zip",ROOT/"fixtures/studio-controlled-vegetation.zip"]
    args=["--main-pack",PACK] if PACK else ["--path",ROOT]
    if not PACK:
        run(["--path",ROOT,"--editor","--import","--quit"],tmp,tmp/"source-home")
    run([*args,"--script",ROOT/"tests/portable_projects_smoke.gd","--",*fixtures,tmp],tmp,tmp/"source-home","R54 PORTABLE EXPORT: 0 errors / 22 checks")
    for mode in ("textured","free","horror","action","survival","exploration"):
        project=tmp/mode
        project.mkdir()
        with zipfile.ZipFile(tmp/(mode+".zip")) as z:
            assert z.testzip() is None
            names={i.filename for i in z.infolist() if not i.is_dir()}
            assert {"project.godot","world.scn","README.md","LICENSE","scripts/walker.gd","scripts/walker.gd.uid"}<=names
            scripts={n for n in names if n.endswith(".gd")}
            allowed={"project.godot","world.scn","README.md","LICENSE","THIRD-PARTY-NOTICES.txt","ASSET-PACK-NOTICES.txt"}|scripts|{n+".uid" for n in scripts}
            assert names<=allowed and {n+".uid" for n in scripts}<=names
            for n in scripts:
                assert n.startswith("scripts/") and len(pathlib.PurePosixPath(n).parts)==2 and ".." not in pathlib.PurePosixPath(n).parts
                assert z.read(n+".uid")== (ROOT/(n+".uid")).read_bytes()
                assert z.read(n)==(ROOT/("templates/"+pathlib.PurePosixPath(n).name+".txt")).read_bytes()
            for item in z.infolist():
                assert not stat.S_ISLNK(item.external_attr>>16) and not pathlib.PurePosixPath(item.filename).is_absolute() and ".." not in pathlib.PurePosixPath(item.filename).parts
            z.extractall(project)
        shutil.copy2(ROOT/"tests/portable_project_standalone.gd",project/"verify.gd")
        home=tmp/(mode+"-home")
        run(["--path",project,"--editor","--import","--quit"],tmp,home)
        title=name_from_fixture(fixtures[0 if mode=="textured" else 1])
        run(["--path",project,"--script","verify.gd","--",mode,title],tmp,home,"R54 STANDALONE "+mode+": 0 errors")
        run(["--path",project,"--quit-after","10"],tmp,home)
print("R54 PORTABLE PROJECTS: all six archives reopen and run independently")
