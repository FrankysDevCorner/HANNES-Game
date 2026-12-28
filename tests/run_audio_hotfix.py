"""Focused R35.1 gate: asset PCM, Audio Studio, spatial water and exports.
Usage: python tests/run_audio_hotfix.py native|web
The full historical R35 gate is preserved; this targeted gate is for the
asset-only woodland hotfix, not a substitute for full regression on code changes.
"""
import os,re,shutil,subprocess,sys,tempfile,zipfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
GODOT=shutil.which('godot') or shutil.which('godot4')
MODE=sys.argv[1] if len(sys.argv)==2 else ''
assert GODOT and MODE in ('native','web')

def check(args,cwd,expected=None):
    p=subprocess.run([GODOT,'--headless',*map(str,args)],cwd=cwd,capture_output=True,text=True,timeout=180)
    log=p.stdout+p.stderr; print(log,flush=True)
    if p.returncode or re.search(r'(?m)^(?:SCRIPT ERROR|ERROR|FAIL):',log) or (expected and expected not in log):
        raise SystemExit(f'Godot failed: {expected or args}')

with tempfile.TemporaryDirectory(prefix='hannes-r351-audio-') as name, tempfile.TemporaryDirectory(prefix='hannes-r351-config-') as config:
    os.environ['XDG_DATA_HOME']=config
    temp=Path(name)
    base=['--path',ROOT] if MODE=='native' else ['--main-pack',ROOT/'web-runtime/index.pck']
    def suite(script,params,expected):
        check([*base,'--script',ROOT/'tests'/script,*params],temp,expected)
    suite('woodland_pauses_smoke.gd',[],'R35.1 WOODLAND: 0 errors / 15 checks')
    r34=temp/'r34'; r34.mkdir()
    suite('audio_studio_smoke.gd',['--',ROOT/'fixtures/studio-controlled-vegetation.zip',r34,ROOT/'fixtures/studio-neutral-anchors.zip'],'R34 AUDIO STUDIO: 0 errors / 78 checks')
    r35=temp/'r35';r35.mkdir()
    suite('spatial_water_smoke.gd',['--',ROOT/'fixtures/studio-water.zip',ROOT/'fixtures/studio-lakes.zip',ROOT/'fixtures/studio-world.zip',r35],'R35 SPATIAL WATER: 0 errors / 46 checks')
    for directory,suite_file,mode_ids,expected_fmt,birds in [
        (r34,'audio_studio_smoke.gd',('experiment','horror','action','survival','exploration'),'R34 AUDIO STANDALONE {}: 0 errors / 5 checks',{'experiment','exploration'}),
        (r35,'spatial_water_smoke.gd',('experiment','horror'),'R35 SPATIAL STANDALONE {}: 0 errors / 6 checks',{'experiment','horror'}),
    ]:
        for mode in mode_ids:
            project=directory/mode;project.mkdir()
            with zipfile.ZipFile(directory/(mode+'.zip')) as z:
                assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
                z.extractall(project)
            shutil.copyfile(ROOT/'tests'/suite_file,project/'verify.gd')
            if mode in birds: shutil.copyfile(ROOT/'tests/woodland_pauses_smoke.gd',project/'verify_birds.gd')
            check(['--path',project,'--editor','--import','--quit'],temp)
            check(['--path',project,'--script','verify.gd','--','standalone',mode],temp,expected_fmt.format(mode))
            if mode in birds:
                check(['--path',project,'--script','verify_birds.gd','--','standalone'],temp,'R35.1 WOODLAND EXPORT: 0 errors / 14 checks')
    print(f'R35.1 {MODE.upper()} FOCUSED AUDIO GATE: 232 checks, seven independent projects; asset pauses verified in four exports.')
