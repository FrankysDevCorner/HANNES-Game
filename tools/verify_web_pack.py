"""Verify the generated Web resource pack using the native Godot executable.
This intentionally does not claim that WebAssembly executes in a browser.
Usage: python tools/verify_web_pack.py web-runtime/index.pck
"""
import pathlib
import shutil
import subprocess
import sys
import tempfile
import zipfile
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
GODOT = shutil.which('godot') or shutil.which('godot4')
if len(sys.argv) != 2 or not GODOT:
    raise SystemExit(__doc__)
pack = pathlib.Path(sys.argv[1]).resolve(strict=True)

def with_script_uids(expected):
    return expected | {name+'.uid' for name in expected if name.endswith('.gd')}

def check(args, cwd, expected=None):
    p = subprocess.run([GODOT,'--headless',*map(str,args)], cwd=cwd,
                       capture_output=True,text=True,timeout=180)
    log = p.stdout+p.stderr
    print(log,flush=True)
    if p.returncode or re.search(r'(?m)^(?:SCRIPT ERROR|ERROR):',log) or (expected and expected not in log):
        raise SystemExit('Web pack verification failed')

with tempfile.TemporaryDirectory(prefix='hannes-web-pack-test-') as name:
    temp = pathlib.Path(name)
    archive = temp/'world.zip'
    check(['--main-pack',pack,'--script',ROOT/'tests/web_pack_smoke.gd','--',
           ROOT/'fixtures/studio-controlled-vegetation.zip',archive],temp,
          'PACKED WEB PROJECT: 64 chunks; 66 trees; exported ZIP')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()} == with_script_uids({'project.godot','scripts/walker.gd','world.scn','LICENSE','README.md'})
        z.extractall(standalone)
    shutil.copy2(ROOT/'tests/verify_controlled_vegetation_export.gd',standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--fixed-fps','60','--script','verify.gd'],temp,'CONTROLLED STANDALONE SUMMARY 9/9 passed')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: native verification of exported Web PCK, project ZIP and standalone world (9/9).')

# R12: the same PCK imports a real Studio fixture with all four catalog assets.
with tempfile.TemporaryDirectory(prefix='hannes-web-pack-assets-') as name:
    temp=pathlib.Path(name)
    archive=temp/'assets.zip'
    script=ROOT/'tests/asset_placement_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',
           ROOT/'fixtures/studio-asset-placement.zip',archive],temp,
          'PASS: packed Game imported Asset Placement and exported project')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()} == with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','world.scn','LICENSE','README.md'})
        z.extractall(standalone)
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script',script,'--','standalone'],temp,
          'PASS: standalone Asset Placement positions, rotations, scale and collision')
print('PASS: R12 assets, validation, clearance and independent project export.')

# R13: imported user-supplied GLB, shared embedded resources and ground anchoring.
with tempfile.TemporaryDirectory(prefix='hannes-web-pack-models-') as name:
    temp=pathlib.Path(name)
    archive=temp/'models.zip'
    script=ROOT/'tests/custom_model_smoke.gd'
    source=ROOT/'fixtures/studio-custom-models.zip'
    check(['--main-pack',pack,'--script',script,'--',source,archive],temp,
          'PASS: packed Game imported custom GLB models and exported project')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()} == with_script_uids({'project.godot','world.scn','scripts/walker.gd','scripts/footstep_player.gd','LICENSE','README.md'})
        z.extractall(standalone)
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script',script,'--','standalone'],temp,
          'PASS: standalone custom models, embedded texture and collision')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R13 custom model import and independent project export.')

# Negative cases are derived from the exact authored fixture.
import json
with tempfile.TemporaryDirectory(prefix='hannes-rejected-models-') as name:
    temp=pathlib.Path(name)
    with zipfile.ZipFile(ROOT/'fixtures/studio-custom-models.zip') as z:
        entries={n:z.read(n) for n in z.namelist()}
    manifest=json.loads(entries['world.json'])
    modelpath=next(n for n in entries if n.startswith('models/'))
    cases={}
    cases['missing']={k:v for k,v in entries.items() if k!=modelpath}
    cases['altered']={**entries,modelpath:entries[modelpath][:-1]+bytes([entries[modelpath][-1]^1])}
    cases['extra']={**entries,'untrusted.gd':b'not loaded'}
    bad=json.loads(entries['world.json']);bad['models']=[]
    cases['undeclared']={**entries,'world.json':json.dumps(bad).encode()}
    paths=[]
    for name,payload in cases.items():
        path=temp/(name+'.zip')
        with zipfile.ZipFile(path,'w') as z:
            for n,data in payload.items():z.writestr(n,data)
        paths.append(path)
    check(['--main-pack',pack,'--script',ROOT/'tests/custom_model_rejection.gd','--',*paths],temp,
          'PASS: malformed custom model archives rejected')

# R14: a shared original GLB is placed as both a prop and authored buildings,
# including one undersized pad, one larger pad, and an unchanged default building.
with tempfile.TemporaryDirectory(prefix='hannes-web-pack-buildings-') as name:
    temp=pathlib.Path(name)
    archive=temp/'buildings.zip'
    script=ROOT/'tests/custom_building_smoke.gd'
    source=ROOT/'fixtures/studio-custom-buildings.zip'
    check(['--main-pack',pack,'--script',script,'--',source,archive],temp,
          'PASS: packed Game imported custom Building Pad models and exported project')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()} == with_script_uids({'project.godot','world.scn','scripts/walker.gd','scripts/footstep_player.gd','LICENSE','README.md'})
        z.extractall(standalone)
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script',script,'--','standalone'],temp,
          'PASS: standalone custom buildings, fit, texture and collision')
    check(['--path',standalone,'--quit-after','20'],temp)
    with zipfile.ZipFile(source) as z:
        entries={n:z.read(n) for n in z.namelist()}
    cases=[]
    for name,value in [('unknown','model-'+'0'*64),('path','../../untrusted.gd'),('null',None)]:
        manifest=json.loads(entries['world.json'])
        next(b for b in manifest['buildings'] if 'model' in b)['model']=value
        path=temp/('invalid-building-'+name+'.zip')
        with zipfile.ZipFile(path,'w') as z:
            for n,data in entries.items():z.writestr(n,json.dumps(manifest).encode() if n=='world.json' else data)
        cases.append(path)
    check(['--main-pack',pack,'--script',ROOT/'tests/custom_model_rejection.gd','--',*cases],temp,
          'PASS: malformed custom model archives rejected')
print('PASS: R14 custom building fit, shared model pool, validation and independent project export.')

# R15: the original authored open and covered models use their actual collision
# decks, fit the span and width on a grade, and coexist with the default bridge.
with tempfile.TemporaryDirectory(prefix='hannes-web-pack-bridges-') as name:
    temp=pathlib.Path(name)
    archive=temp/'bridges.zip'
    script=ROOT/'tests/custom_bridge_smoke.gd'
    source=ROOT/'fixtures/studio-custom-bridges.zip'
    check(['--main-pack',pack,'--script',script,'--',source,archive],temp,
          'PASS: packed Game imported custom Bridge Anchors models and exported project')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()} == with_script_uids({'project.godot','world.scn','scripts/walker.gd','scripts/footstep_player.gd','LICENSE','README.md'})
        z.extractall(standalone)
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script',script,'--','standalone'],temp,
          'PASS: standalone custom bridges, anchor fit, texture and deck collision')
    check(['--path',standalone,'--quit-after','20'],temp)
    with zipfile.ZipFile(source) as z:
        entries={n:z.read(n) for n in z.namelist()}
    cases=[]
    for name,key,value in [('unknown','model','model-'+'0'*64),('path','model','../../untrusted.gd'),('axis','axis','Y'),('deck','deck',1.1),('null','deck',None)]:
        manifest=json.loads(entries['world.json'])
        next(b for b in manifest['bridges'] if 'model' in b)[key]=value
        path=temp/('invalid-bridge-'+name+'.zip')
        with zipfile.ZipFile(path,'w') as z:
            for n,data in entries.items():z.writestr(n,json.dumps(manifest).encode() if n=='world.json' else data)
        cases.append(path)
    check(['--main-pack',pack,'--script',ROOT/'tests/custom_model_rejection.gd','--',*cases],temp,
          'PASS: malformed custom model archives rejected')
    manifest=json.loads(entries['world.json'])
    next(b for b in manifest['bridges'] if 'model' in b)['deck']=.65
    path=temp/'unsuitable-bridge.zip'
    with zipfile.ZipFile(path,'w') as z:
        for n,data in entries.items():z.writestr(n,json.dumps(manifest).encode() if n=='world.json' else data)
    check(['--main-pack',pack,'--script',script,'--','warning',path],temp,
          'PASS: unsuitable bridge skipped and Studio receives a readable placement warning')
print('PASS: R15 custom bridge anchor fit, actual deck collision, validation and independent project export.')

# R17: test actual embedded models, local choices, textured forest and the
# independent scene generated directly by the final Web resource pack.
with tempfile.TemporaryDirectory(prefix='hannes-web-pack-library-') as name:
    temp=pathlib.Path(name)
    check(['--main-pack',pack,'--script',ROOT/'tests/library_inventory_smoke.gd'],temp,'GAME READY INVENTORY: 118/118')
    for fixture,script,marker,standalone_marker in [
        ('studio-neutral-anchors.zip','game_asset_smoke.gd','GAME ASSET LIBRARY: 0 errors','GAME ASSET STANDALONE: 0 errors'),
        ('studio-controlled-vegetation.zip','stylized_forest_smoke.gd','STYLIZED FOREST: 0 errors','STYLIZED FOREST STANDALONE: 0 errors'),
        ('studio-neutral-anchors.zip','world_edit_smoke.gd','WORLD EDIT: 0 errors','WORLD EDIT STANDALONE: 0 errors'),
        ('studio-controlled-vegetation.zip','vegetation_mix_smoke.gd','VEGETATION MIX: 0 errors / 86 checks','VEGETATION MIX STANDALONE: 0 errors / 16 checks'),
    ]:
        archive=temp/(script+'.zip')
        standalone=temp/(script+'-standalone');standalone.mkdir()
        check(['--main-pack',pack,'--script',ROOT/'tests'/script,'--',ROOT/'fixtures'/fixture,archive],temp,marker)
        with zipfile.ZipFile(archive) as z:
            assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
            assert b'Ember Vale' in z.read('HANNES-MODELS.txt')
            z.extractall(standalone)
        shutil.copy2(ROOT/'tests'/script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,standalone_marker)
        check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R19 direct world editor, catalog assets, preferences, mixed vegetation and isolated project exports from final Web pack.')

with tempfile.TemporaryDirectory(prefix='hannes-web-pack-overlap-') as name:
    temp=pathlib.Path(name)
    archive=temp/'project.zip'
    script=ROOT/'tests/vegetation_overlap_smoke.gd'
    standalone=temp/'standalone';standalone.mkdir()
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-two-vegetation-separate.zip',ROOT/'fixtures/studio-two-vegetation-overlap.zip',archive],temp,'VEGETATION OVERLAP: 0 errors / 36 checks')
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert b'Ember Vale' in z.read('HANNES-MODELS.txt')
        z.extractall(standalone)
    shutil.copy2(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'VEGETATION OVERLAP STANDALONE: 0 errors / 7 checks')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R19.1 two authored Studio vegetation nodes, category-specific overlap and standalone export.')

with tempfile.TemporaryDirectory(prefix='hannes-r22-web-grass-') as name:
    temp=pathlib.Path(name)
    archive=temp/'grass.zip'
    script=ROOT/'tests/grass_chunks_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',archive],temp,'GRASS CHUNKS: 0 errors / 33 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/vegetation_batch.gd')==(ROOT/'scripts/vegetation_batch.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'GRASS STANDALONE: 0 errors / 5 checks')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R22 grass MultiMesh cells and portable export verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r23-web-instancing-') as name:
    temp=pathlib.Path(name)
    archive=temp/'vegetation.zip'
    script=ROOT/'tests/vegetation_instancing_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-two-vegetation-overlap.zip',archive],temp,'VEGETATION INSTANCING: 0 errors / 83 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/vegetation_batch.gd')==(ROOT/'scripts/vegetation_batch.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'VEGETATION INSTANCING STANDALONE: 0 errors / 15 checks')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R23 all-category vegetation MultiMesh, legacy forest, collisions and portable export verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r60-route-') as name:
    temp=pathlib.Path(name)
    source=ROOT
    script=source/'tests/horror_route_smoke.gd'
    fixture=source/'fixtures/studio-controlled-vegetation.zip'
    check(['--main-pack',pack,'--script',script,'--',fixture,temp],temp,'R61 ROUTE: 0 errors / 59 checks')
    standalone=temp/'standalone'
    with zipfile.ZipFile(temp/'route.zip') as z:
        assert z.read('scripts/horror_mode.gd')==(source/'scripts/horror_mode.gd').read_bytes()
        assert b'10 seconds' in z.read('README.md') and b'take the fuse' in z.read('README.md')
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'R61 STANDALONE: 0 errors / 19 checks')
    with zipfile.ZipFile(temp/'antenna.zip') as z:
        instructions=z.read('README.md')
        assert instructions.index(b'Link the antenna') < instructions.index(b'take the fuse')
        z.extractall(temp/'ordered')
    standalone=temp/'ordered'
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--script','verify.gd','--','standalone-goals'],temp,'R61 STANDALONE: 0 errors / 8 checks')
with tempfile.TemporaryDirectory(prefix='hannes-r24-web-horror-') as name:
    temp=pathlib.Path(name)
    archive=temp/'horror.zip'
    script=ROOT/'tests/horror_mode_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',archive],temp,'HORROR MODE: 0 errors / 41 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','scripts/horror_mode.gd','scripts/chase_navigation.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/horror_mode.gd')==(ROOT/'scripts/horror_mode.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'HORROR STANDALONE: 0 errors / 22 checks')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R24 Experiment and Survival Horror, mission state, R23 vegetation and portable export verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r25-packs-') as name:
    temp=pathlib.Path(name)
    archive=temp/'pack.zip'
    check(['--main-pack',pack,'--fixed-fps','60','--script',ROOT/'tests/asset_packs_smoke.gd','--',ROOT/'fixtures',archive],temp,'ASSET PACKS SUMMARY 22/22 passed')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'ASSET-PACK-NOTICES.txt' in z.namelist()
        z.extractall(standalone)
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script',ROOT/'tests/verify_pack_export.gd'],temp,'PACK STANDALONE: embedded model and collision verified')
with tempfile.TemporaryDirectory(prefix='hannes-r26-studio-') as name:
    temp=pathlib.Path(name)
    pack_file=temp/'holiday.hannespack'
    check(['--main-pack',pack,'--fixed-fps','60','--script',ROOT/'tests/asset_pack_studio_smoke.gd','--',ROOT/'fixtures',pack_file],temp,'ASSET PACK STUDIO SUMMARY 33/33 passed')
    assert pack_file.is_file() and pack_file.stat().st_size>0

with tempfile.TemporaryDirectory(prefix='hannes-r27-web-action-') as name:
    temp=pathlib.Path(name)
    archive=temp/'action.zip'
    script=ROOT/'tests/action_mode_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',archive],temp,'ACTION MODE: 0 errors / 46 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','scripts/action_mode.gd','scripts/chase_navigation.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/action_mode.gd')==(ROOT/'scripts/action_mode.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'ACTION STANDALONE: 0 errors / 29 checks')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R27 Action FPS combat, mode transitions, theme roles and portable export verified from Web PCK.')


with tempfile.TemporaryDirectory(prefix='hannes-r28-web-survival-') as name:
    temp=pathlib.Path(name)
    archive=temp/'survival.zip'
    script=ROOT/'tests/survival_mode_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',archive],temp,'SURVIVAL MODE: 0 errors / 55 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','scripts/survival_mode.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/survival_mode.gd')==(ROOT/'scripts/survival_mode.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'SURVIVAL STANDALONE: 0 errors / 38 checks')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R28 Survival expedition, mode transitions, theme roles and portable export verified from Web PCK.')


with tempfile.TemporaryDirectory(prefix='hannes-r29-web-exploration-') as name:
    temp=pathlib.Path(name)
    archive=temp/'exploration.zip'
    script=ROOT/'tests/exploration_mode_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',archive],temp,'EXPLORATION MODE: 0 errors / 60 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','scripts/exploration_mode.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/exploration_mode.gd')==(ROOT/'scripts/exploration_mode.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'EXPLORATION STANDALONE: 0 errors / 42 checks')
    check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R29 Exploration survey, terrain map, mode transitions, theme role and portable export verified from Web PCK.')


with tempfile.TemporaryDirectory(prefix='hannes-r30-web-rules-') as name:
    temp=pathlib.Path(name)
    script=ROOT/'tests/game_mode_studio_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',temp,ROOT/'fixtures/studio-neutral-anchors.zip'],temp,'GAME MODE STUDIO: 0 errors / 76 checks')
    for mode,count in [('horror',7),('action',9),('survival',10),('exploration',7)]:
        standalone=temp/mode;standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd',f'scripts/{mode}_mode.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'} | ({'scripts/chase_navigation.gd'} if mode in ('horror','action') else set()))
            assert z.read(f'scripts/{mode}_mode.gd')==(ROOT/'scripts'/f'{mode}_mode.gd').read_bytes()
            assert b'Configured game rules (embedded in the mission)' in z.read('README.md')
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'RULES STANDALONE {mode}: 0 errors / {count} checks')
        check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R30 Game Mode Studio rules, profile persistence, mode transitions and all four configured portable exports verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r31-web-navigation-') as name:
    temp=pathlib.Path(name)
    check(['--main-pack',pack,'--script',ROOT/'tests/navigation_smoke.gd','--',ROOT/'fixtures/studio-controlled-vegetation.zip',ROOT/'fixtures/studio-neutral-anchors.zip',ROOT/'fixtures/studio-world.zip'],temp,'R77 NAVIGATION: 0 errors / 56 checks')
print('PASS: R31 unified navigation, draft isolation, geometry and bare-world asset packs verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r32-web-environment-') as name:
    temp=pathlib.Path(name)
    script=ROOT/'tests/environment_studio_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',temp,ROOT/'fixtures/studio-neutral-anchors.zip'],temp,'R32 ENVIRONMENT: 0 errors / 75 checks')
    for mode in ('experiment','horror','action','survival','exploration'):
        standalone=temp/mode;standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'world.scn' in z.namelist()
            assert not any(n.startswith('hannes_environment/') for n in z.namelist())
            assert b'All material textures, skies and enabled audio are embedded' in z.read('README.md')
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'R32 ATMOSPHERE STANDALONE {mode}: 0 errors / 7 checks')
        check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R32 Environment Studio and all five independent atmosphere exports verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r33-web-mode-atmospheres-') as name:
    temp=pathlib.Path(name)
    script=ROOT/'tests/mode_atmospheres_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',temp,ROOT/'fixtures/studio-neutral-anchors.zip'],temp,'R33 MODE ATMOSPHERES: 0 errors / 58 checks')
    for mode in ('experiment','horror','horror-world','action','survival','exploration'):
        standalone=temp/mode;standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'world.scn' in z.namelist()
            assert not any(n.startswith('hannes_environment/') for n in z.namelist())
            assert b'All material textures, skies and enabled audio are embedded' in z.read('README.md')
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'R33 STANDALONE {mode}: 0 errors / 5 checks')
        check(['--path',standalone,'--quit-after','20'],temp)
print('PASS: R33 per-mode atmospheres and six independent exports verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r81-preferences-') as name:
    check(['--main-pack',pack,'--script',ROOT/'tests/preferences_smoke.gd','--',ROOT/'fixtures/studio-neutral-anchors.zip',name],pathlib.Path(name),'R81 PREFERENCES: 0 errors / 36 checks')

with tempfile.TemporaryDirectory(prefix='hannes-r34-web-audio-studio-') as name:
    temp=pathlib.Path(name)
    script=ROOT/'tests/audio_studio_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',temp,ROOT/'fixtures/studio-neutral-anchors.zip'],temp,'R34 AUDIO STUDIO: 0 errors / 78 checks')
    for mode in ('experiment','horror','action','survival','exploration'):
        standalone=temp/mode;standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'world.scn' in z.namelist()
            assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
            assert b'All material textures, skies and enabled audio are embedded' in z.read('README.md')
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'R34 AUDIO STANDALONE {mode}: 0 errors / 5 checks')
print('PASS: R34 Audio Studio and all five independent audio exports verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r35-web-spatial-water-') as name:
    temp=pathlib.Path(name)
    script=ROOT/'tests/spatial_water_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-water.zip',ROOT/'fixtures/studio-lakes.zip',ROOT/'fixtures/studio-world.zip',temp],temp,'R35 SPATIAL WATER: 0 errors / 46 checks')
    for mode in ('experiment','horror'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'scripts/spatial_water_player.gd' in z.namelist()
            assert z.read('scripts/spatial_water_player.gd')==(ROOT/'scripts/spatial_water_player.gd').read_bytes()
            assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'R35 SPATIAL STANDALONE {mode}: 0 errors / 6 checks')
print('PASS: R35 spatial water and both independent audio exports verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r351-web-woodland-') as name:
    check(['--main-pack',pack,'--script',ROOT/'tests/woodland_pauses_smoke.gd'],pathlib.Path(name),'R35.1 WOODLAND: 0 errors / 15 checks')

with tempfile.TemporaryDirectory(prefix='hannes-r36-web-footsteps-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/footsteps_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',ROOT/'fixtures/studio-neutral-anchors.zip',temp],temp,'R36 FOOTSTEPS: 0 errors / 57 checks')
    for mode in ('experiment','horror'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'scripts/footstep_player.gd' in z.namelist()
            assert z.read('scripts/footstep_player.gd')==(ROOT/'scripts/footstep_player.gd').read_bytes()
            assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'R36 FOOTSTEPS STANDALONE {mode}: 0 errors / 7 checks')
print('PASS: R36 footsteps and both independent exports verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r37-web-events-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/event_audio_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',ROOT/'fixtures/studio-neutral-anchors.zip',temp],temp,'R37 EVENT AUDIO: 0 errors / 85 checks')
    with zipfile.ZipFile(temp/'silent.zip') as z:
        assert 'scripts/event_audio.gd' not in z.namelist()
    for mode in ('experiment','horror','action','survival','exploration'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert z.read('scripts/event_audio.gd')==(ROOT/'scripts/event_audio.gd').read_bytes()
            assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'R37 EVENT STANDALONE {mode}: 0 errors / 6 checks')
print('PASS: R37 event audio and all five independent exports verified from Web PCK.')
with tempfile.TemporaryDirectory(prefix="hannes-r87-collection-") as name:
    temp=pathlib.Path(name)
    check(["--main-pack",pack,"--script",ROOT/"tests/collection_smoke.gd","--",ROOT/"docs/examples/themes",ROOT/"fixtures",temp],temp,"R87 COLLECTION: 0 errors / 405 checks")
    for theme in ("deadwood","rust-county","sunny-shores"):
        with zipfile.ZipFile(temp/(theme+".hannesworld")) as archive:
            assert archive.testzip() is None
            assert archive.read("pack-"+theme+".hannespack")== (ROOT/"docs/examples/themes"/(theme.title()+".hannespack")).read_bytes()
        with zipfile.ZipFile(temp/(theme+".zip")) as archive:
            assert archive.testzip() is None
            assert theme.title().replace("-"," ").encode() in archive.read("ASSET-PACK-NOTICES.txt")

with tempfile.TemporaryDirectory(prefix="hannes-r86-themes-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/themes_smoke.gd"
    inputs=["--script",script,"--",ROOT/"docs/examples/themes",ROOT/"fixtures",temp]
    check(["--main-pack",pack,*inputs],temp,"R86 THEMES: 0 errors / 85 checks")
    standalone=temp/"standalone"
    with zipfile.ZipFile(temp/"play.zip") as z:
        assert z.testzip() is None
        assert z.read("scripts/world_events.gd")== (ROOT/"scripts/world_events.gd").read_bytes()
        z.extractall(standalone)
    check(["--path",standalone,"--script",script,"--","standalone"],temp,"R86 THEMES: 0 errors / 4 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r85-events-ui-") as name:
    temp=pathlib.Path(name)
    check(["--main-pack",pack,"--script",ROOT/"tests/events_ui_smoke.gd","--",ROOT/"fixtures/studio-neutral-anchors.zip",temp],temp,"R85 EVENTS UI: 0 errors / 22 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r84-devices-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/devices_smoke.gd"
    assert (ROOT/"templates/event_devices.gd.txt").read_bytes()==(ROOT/"scripts/event_devices.gd").read_bytes()
    check(["--main-pack",pack,"--script",script,"--",ROOT/"fixtures/studio-neutral-anchors.zip",temp],temp,"R84 DEVICES: 0 errors / 191 checks")
    for mode in ("horror","action","survival","exploration","ridge"):
        standalone=temp/mode
        with zipfile.ZipFile(temp/(mode+".zip")) as z:
            assert z.testzip() is None
            assert z.read("scripts/event_devices.gd")==(ROOT/"scripts/event_devices.gd").read_bytes()
            assert not {"scripts/object_placement.gd","scripts/event_editor.gd","scripts/event_zone_map.gd","scripts/terrain_map.gd"}.intersection(z.namelist())
            z.extractall(standalone)
        check(["--path",standalone,"--script",script,"--","standalone",mode],temp,"R84 DEVICES: 0 errors / 19 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r83-zones-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/event_zones_smoke.gd"
    assert (ROOT/"templates/world_events.gd.txt").read_bytes()==(ROOT/"scripts/world_events.gd").read_bytes()
    check(["--main-pack",pack,"--script",script,"--",ROOT/"fixtures/studio-neutral-anchors.zip",temp],temp,"R83 EVENT ZONES: 0 errors / 132 checks")
    for mode in ("horror","action","survival","exploration","ridge"):
        standalone=temp/mode
        with zipfile.ZipFile(temp/(mode+".zip")) as z:
            assert z.testzip() is None
            assert z.read("scripts/world_events.gd")==(ROOT/"scripts/world_events.gd").read_bytes()
            assert not {"scripts/event_editor.gd","scripts/event_zone_map.gd","scripts/terrain_map.gd"}.intersection(z.namelist())
            z.extractall(standalone)
        check(["--path",standalone,"--script",script,"--","standalone",mode],temp,"R83 EVENT ZONES: 0 errors / 10 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r82-events-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/world_events_smoke.gd"
    assert (ROOT/"templates/world_events.gd.txt").read_bytes()==(ROOT/"scripts/world_events.gd").read_bytes()
    check(["--main-pack",pack,"--script",script,"--",ROOT/"fixtures/studio-neutral-anchors.zip",temp],temp,"R82 WORLD EVENTS: 0 errors / 115 checks")
    for mode in ("horror","action","survival","exploration","ridge"):
        standalone=temp/mode
        with zipfile.ZipFile(temp/(mode+".zip")) as z:
            assert z.testzip() is None
            assert z.read("scripts/world_events.gd")==(ROOT/"scripts/world_events.gd").read_bytes()
            assert "scripts/event_editor.gd" not in z.namelist()
            z.extractall(standalone)
        check(["--path",standalone,"--script",script,"--","standalone",mode],temp,"R82 WORLD EVENTS: 0 errors / 13 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r80-mission-tools-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/mission_tools_smoke.gd"
    check(["--main-pack",pack,"--script",script,"--",ROOT/"fixtures/studio-neutral-anchors.zip",temp],temp,"R80 MISSION TOOLS: 0 errors / 83 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r72-missions-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/mission_designer_smoke.gd"
    check(["--main-pack",pack,"--script",script,"--",ROOT/"fixtures/studio-neutral-anchors.zip",temp],temp,"R72 MISSION DESIGNER: 0 errors / 78 checks")
    for kind,count in [("horror",10),("action",12),("survival",8),("exploration",7)]:
        with zipfile.ZipFile(temp/(kind+".zip")) as z:
            assert z.testzip() is None
            assert "scripts/mission_designer.gd" not in z.namelist()
            assert z.read("scripts/mission_sequence.gd")==(ROOT/"scripts/mission_sequence.gd").read_bytes()
            z.extractall(temp/kind)
        check(["--path",temp/kind,"--script",script,"--","standalone",kind],temp,f"R72 MISSION DESIGNER: 0 errors / {count} checks")

with tempfile.TemporaryDirectory(prefix="hannes-r71-anchors-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/gameplay_anchors_smoke.gd"
    check(["--main-pack",pack,"--script",script,"--",ROOT/"fixtures/studio-neutral-anchors.zip",temp],temp,"R71 GAMEPLAY ANCHORS: 0 errors / 59 checks")
    for kind,count in [("horror",6),("action",5),("survival",2),("exploration",3)]:
        with zipfile.ZipFile(temp/(kind+".zip")) as z:
            assert z.testzip() is None
            assert "scripts/gameplay_anchor_panel.gd" not in z.namelist()
            z.extractall(temp/kind)
        check(["--path",temp/kind,"--script",script,"--","standalone",kind],temp,f"R71 GAMEPLAY ANCHORS: 0 errors / {count} checks")

with tempfile.TemporaryDirectory(prefix="hannes-r70-pack-enemy-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/enemy_audio_smoke.gd"
    check(["--main-pack",pack,"--script",script,"--",ROOT/"fixtures/studio-neutral-anchors.zip",ROOT/"hannes_audio/events/pickup.wav",temp],temp,"R70 ENEMY AUDIO: 0 errors / 30 checks")
    with zipfile.ZipFile(temp/"mix.zip") as z:
        assert z.read("scripts/event_audio.gd")== (ROOT/"scripts/event_audio.gd").read_bytes()
        z.extractall(temp/"standalone")
    check(["--path",temp/"standalone","--script",script,"--","standalone"],temp,"R70 ENEMY AUDIO: 0 errors / 16 checks")

with tempfile.TemporaryDirectory(prefix='hannes-r38-web-sounds-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/sound_library_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',ROOT/'fixtures/studio-neutral-anchors.zip',temp],temp,'R38 SOUND LIBRARY: 0 errors / 42 checks')
    for mode in ('experiment','action'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert not any(n.startswith('hannes_audio/') or 'sound_library' in n or 'audio_mixer.gd' in n or n.endswith('.wav') for n in z.namelist())
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'R38 SOUND STANDALONE {mode}: 0 errors / 4 checks')
print('PASS: R38 Sound Library and both independent exports verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r39-web-grounding-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/vegetation_grounding_smoke.gd'; archive=temp/'project.zip'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-grounding-slope.zip',archive],temp,'R39 GROUNDING: 0 errors / 22 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/vegetation_batch.gd' in z.namelist()
        assert 'scripts/vegetation_grounding.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'R39 STANDALONE: 0 errors / 3 checks')
print('PASS: R39 ground contact and independent export verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r40-web-performance-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/auto_performance_smoke.gd'; archive=temp/'project.zip'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-grounding-slope.zip',archive],temp,'R40 AUTO PERFORMANCE: 0 errors / 33 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/vegetation_batch.gd' in z.namelist()
        assert 'scripts/auto_performance.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'R40 STANDALONE: 0 errors / 2 checks')
print('PASS: R40 calibration, rollback, saved renderer and independent export verified from Web PCK.')
with tempfile.TemporaryDirectory(prefix='hannes-r40-clock-') as name:
    check(['--main-pack',pack,'--max-fps','60','--script',ROOT/'tests/auto_performance_clock.gd'],name,'R40 CLOCK: 2/2')

with tempfile.TemporaryDirectory(prefix='hannes-r41-web-world-size-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/world_scale_smoke.gd'; archive=temp/'project.zip'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',ROOT/'fixtures/studio-neutral-anchors.zip',archive],temp,'R41 WORLD SIZE: 0 errors / 29 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/world_scale.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'R41 STANDALONE: 0 errors / 3 checks')
print('PASS: R41 world size and standalone export verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r42-web-world-height-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/world_height_smoke.gd'; archive=temp/'project.zip'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',ROOT/'fixtures/studio-neutral-anchors.zip',archive],temp,'R42 WORLD HEIGHT: 0 errors / 37 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/world_scale.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'R42 STANDALONE: 0 errors / 6 checks')
print('PASS: R42 world height and standalone export verified from Web PCK.')

with tempfile.TemporaryDirectory(prefix='hannes-r43-web-vegetation-area-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/vegetation_area_smoke.gd'; archive=temp/'project.zip'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-controlled-vegetation.zip',archive],temp,'R43 VEGETATION AREA: 0 errors / 28 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/vegetation_layout.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    check(['--path',standalone,'--editor','--import','--quit'],temp)
    check(['--path',standalone,'--script','verify.gd','--','standalone'],temp,'R43 STANDALONE: 0 errors / 3 checks')
print('PASS: R43 vegetation area and standalone export verified from Web PCK.')


with tempfile.TemporaryDirectory(prefix='hannes-r44-web-chase-') as name:
    temp=pathlib.Path(name); script=ROOT/'tests/chase_navigation_smoke.gd'
    check(['--main-pack',pack,'--script',script,'--',ROOT/'fixtures/studio-neutral-anchors.zip',ROOT/'fixtures/studio-controlled-vegetation.zip',temp],temp,'R44 CHASE NAVIGATION: 0 errors / 41 checks')
    for mode in ('action','horror'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert z.read('scripts/chase_navigation.gd')==(ROOT/'scripts/chase_navigation.gd').read_bytes()
            assert 'scripts/horror_planner.gd' not in z.namelist()
            z.extractall(standalone)
        shutil.copy(script,standalone/'verify.gd')
        check(['--path',standalone,'--editor','--import','--quit'],temp)
        check(['--path',standalone,'--script','verify.gd','--','standalone',mode],temp,f'R44 STANDALONE {mode}: 0 errors / 12 checks')
with tempfile.TemporaryDirectory(prefix="hannes-web-senses-") as name:
    temp=pathlib.Path(name)
    script=ROOT/"tests/zombie_senses_smoke.gd"
    check(["--main-pack",pack,"--script",script,"--",ROOT/"fixtures/studio-neutral-anchors.zip",temp],temp,"R69 SENSES: 0 errors / 33 checks")
    with zipfile.ZipFile(temp/"tracking.zip") as z:
        assert z.read("scripts/action_mode.gd")== (ROOT/"scripts/action_mode.gd").read_bytes()
        z.extractall(temp/"standalone")
    check(["--path",temp/"standalone","--script",script,"--","standalone"],temp,"R69 EXPORTED SENSES: 0 errors / 24 checks")
print('PASS: R44 chase navigation and both independent exports verified from Web PCK.')

# R46 first-play on the shipped resource pack, not a source-only simulation.
with tempfile.TemporaryDirectory(prefix="hannes-r46-starter-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/starter_world_smoke.gd","--",ROOT/"fixtures"],pathlib.Path(name),"R46 STARTER WORLD: 21/21 passed")

# R67 shadow coverage: the actual PCK must derive the same settings on import,
# preview, snapshot, portable export and saved-world reload.
with tempfile.TemporaryDirectory(prefix="hannes-r50-shadows-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/terrain_shadows_smoke.gd","--",ROOT/"fixtures/studio-neutral-anchors.zip"],pathlib.Path(name),"R67 SHADOW COVERAGE: 42/42 passed")

with tempfile.TemporaryDirectory(prefix="hannes-r48-map-size-navigation-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/map_size_navigation_smoke.gd","--",ROOT/"fixtures/studio-neutral-anchors.zip"],pathlib.Path(name),"R58 MAP SIZE NAVIGATION: 34/34 passed")

with tempfile.TemporaryDirectory(prefix="hannes-r49-simplified-assets-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/simplified_assets_smoke.gd","--",ROOT/"fixtures"],pathlib.Path(name),"R78 SIMPLIFIED ASSETS: 36/36 passed")

with tempfile.TemporaryDirectory(prefix="hannes-r51-game-modes-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/game_modes_menu_smoke.gd","--",ROOT/"fixtures/studio-controlled-vegetation.zip"],pathlib.Path(name),"R79 GAME MODES: 81/81 passed")
    check(["--main-pack",pack,"--script",ROOT/"tests/game_mode_studio_layout.gd","--",ROOT/"fixtures/studio-controlled-vegetation.zip"],pathlib.Path(name),"MODE STUDIO GEOMETRY: 0 errors")

with tempfile.TemporaryDirectory(prefix="hannes-r52-chunk-textures-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/chunk_textures_smoke.gd","--",ROOT/"fixtures/studio-chunk-textures.zip"],pathlib.Path(name),"CHUNK TEXTURES: 0 errors")

with tempfile.TemporaryDirectory(prefix="hannes-r53-graphics-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/graphics_smoke.gd","--",ROOT/"fixtures/studio-controlled-vegetation.zip"],pathlib.Path(name),"R53 GRAPHICS: 0 errors / 47 checks")

# R54: export from the exact distributed Web pack and reopen all projects.
subprocess.run([sys.executable,str(ROOT/"tools/verify_portable_projects.py"),str(pack)],check=True)

# R55: ensure the action contract is present in the actual served pack.
with tempfile.TemporaryDirectory(prefix="hannes-r55-editor-actions-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/editor_actions_smoke.gd","--",ROOT/"fixtures/studio-controlled-vegetation.zip"],pathlib.Path(name),"R55 EDITOR ACTIONS: 0 errors / 89 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r56-editor-guard-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/editor_guard_smoke.gd","--",ROOT/"fixtures/studio-controlled-vegetation.zip"],pathlib.Path(name),"R56 EDITOR GUARD: 0 errors / 29 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r57-assets-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/asset_workflow_smoke.gd","--",ROOT/"fixtures"],pathlib.Path(name),"R68 ASSET WORKFLOW: 0 errors / 55 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r73-packs-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/pack_changes_smoke.gd","--",ROOT/"fixtures",name],pathlib.Path(name),"R73 PACK CHANGES: 0 errors / 28 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r74-ridge-") as name:
    temp=pathlib.Path(name)
    check(["--main-pack",pack,"--script",ROOT/"tests/ridge_smoke.gd","--",ROOT/"fixtures/studio-neutral-anchors.zip",name],temp,"R74 SIGNAL RIDGE: 0 errors / 32 checks")
    standalone=temp/"export"
    with zipfile.ZipFile(temp/"ridge.zip") as archive:
        archive.extractall(standalone)
    check(["--path",standalone,"--script",ROOT/"tests/ridge_smoke.gd","--","standalone"],temp,"R74 SIGNAL RIDGE: 0 errors / 22 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r75-shuttle-") as name:
    temp=pathlib.Path(name)
    check(["--main-pack",pack,"--script",ROOT/"tests/shuttle_smoke.gd","--",ROOT/"fixtures/studio-neutral-anchors.zip",name],temp,"R75 SHUTTLE: 0 errors / 46 checks")
    standalone=temp/"export"
    with zipfile.ZipFile(temp/"shuttle.zip") as archive:
        archive.extractall(standalone)
    check(["--path",standalone,"--script",ROOT/"tests/shuttle_smoke.gd","--","standalone"],temp,"R75 SHUTTLE: 0 errors / 18 checks")

subprocess.run([sys.executable, str(ROOT/'tests/theme_inventory.py')], check=True)

with tempfile.TemporaryDirectory(prefix="hannes-r89-preview-") as name:
    check(["--main-pack",pack,"--script",ROOT/"tests/asset_preview_smoke.gd","--",ROOT/"fixtures",ROOT/"docs/examples/themes",name],pathlib.Path(name),"R89 ASSET PREVIEW: 0 errors / 25 checks")
