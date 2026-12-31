"""Fail-closed R1 native checks; no Godot editor or web export template required."""
import pathlib, re, subprocess, sys, tempfile, zipfile, shutil
root = pathlib.Path(__file__).resolve().parents[1]
godot = shutil.which('godot') or shutil.which('godot4')
if not godot:
    raise SystemExit('Godot 4.8 is required')
def with_script_uids(expected):
    return expected | {name+'.uid' for name in expected if name.endswith('.gd')}

def run(args, expected=None, project=root):
    p = subprocess.run([godot,'--headless','--path',str(project),*args],capture_output=True,text=True,timeout=180)
    log = p.stdout+p.stderr
    print(log,flush=True)
    if p.returncode or re.search(r'(?m)^(?:SCRIPT ERROR|ERROR):',log):
        raise SystemExit('Godot failed')
    if expected and expected not in log:
        raise SystemExit('Expected test inventory missing: '+expected)
    return log
subprocess.run([sys.executable, str(root/'tests/theme_inventory.py')], check=True)
run(['--editor','--import','--quit'])
log=run(['--fixed-fps','60','--script','tests/smoke.gd'],'SUMMARY 39/39 passed')
run(['--fixed-fps','60','--script','tests/bridge_smoke.gd'],'BRIDGE SUMMARY 27/27 passed')
water_log=run(['--fixed-fps','60','--script','tests/water_smoke.gd'],'WATER SUMMARY 18/18 passed')
run(['--fixed-fps','60','--script','tests/river_edge_smoke.gd'],'RIVER EDGE SUMMARY 14/14 passed')
vegetation_log=run(['--fixed-fps','60','--script','tests/vegetation_smoke.gd'],'VEGETATION SUMMARY 25/25 passed')
controlled_log=run(['--fixed-fps','60','--script','tests/controlled_vegetation_smoke.gd'],'CONTROLLED SUMMARY 32/32 passed')
link_log=run(['--fixed-fps','60','--script','tests/studio_link_smoke.gd'],'STUDIO LINK SUMMARY 21/21 passed')
lakes_log=run(['--fixed-fps','60','--script','tests/water_body_smoke.gd'],'LAKES SUMMARY 20/20 passed')
run(['--fixed-fps','60','--script','tests/building_smoke.gd'],'BUILDING SUMMARY 11/11 passed')
run(['--fixed-fps','60','--script','tests/studio_world_smoke.gd'],'STUDIO WORLD SUMMARY 8/8 passed')
run(['--fixed-fps','60','--script','tests/ui_smoke.gd'],'SUMMARY 17/17 passed')
glb_log=run(['--fixed-fps','60','--script','tests/glb_smoke.gd'],'GLB SUMMARY 63/63 passed')
run(['--fixed-fps','60','--script','tests/glb_ui_smoke.gd'],'GLB UI SUMMARY 10/10 passed')
exports=re.findall(r'^EXPORT (.+)$',log,re.M)
if len(exports)!=2:
    raise SystemExit('Expected two exports')
glb_exports=re.findall(r'^GLB EXPORT (.+)$',glb_log,re.M)
if len(glb_exports)!=1:
    raise SystemExit('Expected one GLB export')
water_exports=re.findall(r'^WATER EXPORT (.+)$',water_log,re.M)
if len(water_exports)!=1:
    raise SystemExit('Expected one water export')
lakes_exports=re.findall(r'^LAKES EXPORT (.+)$',lakes_log,re.M)
if len(lakes_exports)!=1:
    raise SystemExit('Expected one lakes export')
vegetation_exports=re.findall(r'^VEGETATION EXPORT (.+)$',vegetation_log,re.M)
if len(vegetation_exports)!=1:
    raise SystemExit('Expected one vegetation export')
controlled_exports=re.findall(r'^CONTROLLED EXPORT (.+)$',controlled_log,re.M)
if len(controlled_exports)!=1:
    raise SystemExit('Expected one controlled vegetation export')
link_exports=re.findall(r'^STUDIO LINK EXPORT (.+)$',link_log,re.M)
if len(link_exports)!=1:
    raise SystemExit('Expected one Play World export')
for path in exports+glb_exports+water_exports+lakes_exports+vegetation_exports+controlled_exports+link_exports:
    with tempfile.TemporaryDirectory(prefix='hannes-standalone-') as tmp:
        project=pathlib.Path(tmp)
        with zipfile.ZipFile(path) as z:
            if set(i.filename for i in z.infolist() if not i.is_dir()) != with_script_uids({'project.godot','scripts/walker.gd','world.scn','LICENSE','README.md'}):
                raise SystemExit('Unexpected standalone files')
            z.extractall(project)
        is_glb=path in glb_exports
        is_water=path in water_exports
        is_lakes=path in lakes_exports
        is_vegetation=path in vegetation_exports
        is_controlled=path in controlled_exports or path in link_exports
        shutil.copy(root/('tests/verify_controlled_vegetation_export.gd' if is_controlled else 'tests/verify_vegetation_export.gd' if is_vegetation else 'tests/verify_water_bodies_export.gd' if is_lakes else 'tests/verify_water_export.gd' if is_water else 'tests/verify_glb_export.gd' if is_glb else 'tests/verify_export.gd'),project/'verify_export.gd')
        run(['--editor','--import','--quit'],project=project)
        run(['--fixed-fps','60','--script','verify_export.gd'],'CONTROLLED STANDALONE SUMMARY 9/9 passed' if is_controlled else 'VEGETATION STANDALONE SUMMARY 8/8 passed' if is_vegetation else 'LAKES STANDALONE SUMMARY 7/7 passed' if is_lakes else 'WATER STANDALONE SUMMARY 7/7 passed' if is_water else 'GLB STANDALONE SUMMARY 14/14 passed' if is_glb else 'STANDALONE SUMMARY 11/11 passed',project)
        run(['--quit-after','20'],project=project)
print('QUALITY GATE: 381/381 assertions across raster regression, GLB, UI and eight isolated exports.')

# R17: full catalog, transactional neutral anchor assignments and local
# preferences, plus textured forest batching and dependency-free exports.
run(['--script','tests/library_inventory_smoke.gd'],'GAME READY INVENTORY: 118/118')
for fixture,script,marker,standalone_marker in [
    ('studio-neutral-anchors.zip','game_asset_smoke.gd','GAME ASSET LIBRARY: 0 errors','GAME ASSET STANDALONE: 0 errors'),
    ('studio-controlled-vegetation.zip','stylized_forest_smoke.gd','STYLIZED FOREST: 0 errors','STYLIZED FOREST STANDALONE: 0 errors'),
        ('studio-neutral-anchors.zip','world_edit_smoke.gd','WORLD EDIT: 0 errors','WORLD EDIT STANDALONE: 0 errors'),
    ('studio-controlled-vegetation.zip','vegetation_mix_smoke.gd','VEGETATION MIX: 0 errors / 86 checks','VEGETATION MIX STANDALONE: 0 errors / 16 checks'),
]:
    with tempfile.TemporaryDirectory(prefix='hannes-r17-standalone-') as name:
        temp=pathlib.Path(name)
        archive=temp/'project.zip'
        run(['--script','tests/'+script,'--',str(root/'fixtures'/fixture),str(archive)],marker)
        standalone=temp/'standalone';standalone.mkdir()
        with zipfile.ZipFile(archive) as z:
            assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
            assert b'Ember Vale' in z.read('HANNES-MODELS.txt')
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone'],standalone_marker,project=standalone)
        run(['--quit-after','20'],project=standalone)
print('R19 QUALITY GATE: 118/118 catalog assets, direct editor, anchor/forest and mixed vegetation recipes, and four additional isolated exports passed.')

# R19.1 reproduces the overlap bug on genuine Studio exports containing two
# authored nodes rather than synthetic masks inserted after import.
with tempfile.TemporaryDirectory(prefix='hannes-r191-standalone-') as name:
    temp=pathlib.Path(name)
    archive=temp/'project.zip'
    script='vegetation_overlap_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-two-vegetation-separate.zip'),str(root/'fixtures/studio-two-vegetation-overlap.zip'),str(archive)],'VEGETATION OVERLAP: 0 errors / 36 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert b'Ember Vale' in z.read('HANNES-MODELS.txt')
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'VEGETATION OVERLAP STANDALONE: 0 errors / 7 checks',standalone)
    run(['--quit-after','20'],project=standalone)
print('R19.1 QUALITY GATE: multi-node Studio fixtures, category overlaps, bounded recipe union and isolated export passed.')

# R22: portable MultiMesh grass, actual terrain-aligned cells and A/B parity.
assert (root/'scripts/vegetation_batch.gd').read_bytes()==(root/'templates/vegetation_batch.gd.txt').read_bytes()
with tempfile.TemporaryDirectory(prefix='hannes-r22-standalone-') as name:
    temp=pathlib.Path(name)
    archive=temp/'project.zip'
    script='grass_chunks_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(archive)],'GRASS CHUNKS: 0 errors / 33 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/vegetation_batch.gd')==(root/'scripts/vegetation_batch.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'GRASS STANDALONE: 0 errors / 5 checks',standalone)
    run(['--quit-after','20'],project=standalone)
print('R22 QUALITY GATE: 33 terrain-aligned instancing checks, 5 portable scene checks, independent gameplay startup.')

# R23: category-aligned instancing, legacy conifers, collision parity and independent exports.
with tempfile.TemporaryDirectory(prefix='hannes-r23-standalone-') as name:
    temp=pathlib.Path(name)
    archive=temp/'project.zip'
    script='vegetation_instancing_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-two-vegetation-overlap.zip'),str(archive)],'VEGETATION INSTANCING: 0 errors / 83 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/vegetation_batch.gd')==(root/'scripts/vegetation_batch.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'VEGETATION INSTANCING STANDALONE: 0 errors / 15 checks',standalone)
    run(['--quit-after','20'],project=standalone)
print('R23 QUALITY GATE: 83 all-category/legacy forest and collision checks, 15 standalone checks, independent gameplay startup.')

# R24: separate Experiment and Survival Horror; export a fresh portable mission.
assert (root/'scripts/horror_mode.gd').read_bytes()==(root/'templates/horror_mode.gd.txt').read_bytes()
with tempfile.TemporaryDirectory(prefix='hannes-r60-route-') as name:
    temp=pathlib.Path(name)
    source=root
    script=source/'tests/horror_route_smoke.gd'
    fixture=source/'fixtures/studio-controlled-vegetation.zip'
    run(['--script',str(script),'--',str(fixture),str(temp)],'R61 ROUTE: 0 errors / 59 checks')
    standalone=temp/'standalone'
    with zipfile.ZipFile(temp/'route.zip') as z:
        assert z.read('scripts/horror_mode.gd')==(source/'scripts/horror_mode.gd').read_bytes()
        assert b'10 seconds' in z.read('README.md') and b'take the fuse' in z.read('README.md')
        z.extractall(standalone)
    shutil.copy(script,standalone/'verify.gd')
    run(['--script','verify.gd','--','standalone'],'R61 STANDALONE: 0 errors / 19 checks',standalone)
    with zipfile.ZipFile(temp/'antenna.zip') as z:
        instructions=z.read('README.md')
        assert instructions.index(b'Link the antenna') < instructions.index(b'take the fuse')
        z.extractall(temp/'ordered')
    standalone=temp/'ordered'
    shutil.copy(script,standalone/'verify.gd')
    run(['--script','verify.gd','--','standalone-goals'],'R61 STANDALONE: 0 errors / 8 checks',standalone)
with tempfile.TemporaryDirectory(prefix='hannes-r24-standalone-') as name:
    temp=pathlib.Path(name)
    archive=temp/'project.zip'
    script='horror_mode_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(archive)],'HORROR MODE: 0 errors / 41 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','scripts/horror_mode.gd','scripts/chase_navigation.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/horror_mode.gd')==(root/'scripts/horror_mode.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'HORROR STANDALONE: 0 errors / 22 checks',standalone)
    run(['--quit-after','20'],project=standalone)
print('R24 QUALITY GATE: 41 mode/mission/Experiment checks, 22 standalone gameplay checks, independent startup.')
with tempfile.TemporaryDirectory(prefix='hannes-r25-standalone-') as name:
    temp=pathlib.Path(name)
    archive=temp/'pack.zip'
    run(['--fixed-fps','60','--script','tests/asset_packs_smoke.gd','--',str(root/'fixtures'),str(archive)],'ASSET PACKS SUMMARY 22/22 passed')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'ASSET-PACK-NOTICES.txt' in z.namelist()
        z.extractall(standalone)
    shutil.copy(root/'tests/verify_pack_export.gd',standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd'],'PACK STANDALONE: embedded model and collision verified',standalone)
with tempfile.TemporaryDirectory(prefix='hannes-r26-studio-') as name:
    temp=pathlib.Path(name)
    pack=temp/'holiday.hannespack'
    run(['--fixed-fps','60','--script','tests/asset_pack_studio_smoke.gd','--',str(root/'fixtures'),str(pack)],'ASSET PACK STUDIO SUMMARY 33/33 passed')
    assert pack.is_file() and pack.stat().st_size>0

# R27: Action FPS and independent playable export.
assert (root/'scripts/action_mode.gd').read_bytes()==(root/'templates/action_mode.gd.txt').read_bytes()
with tempfile.TemporaryDirectory(prefix='hannes-r27-standalone-') as name:
    temp=pathlib.Path(name)
    archive=temp/'project.zip'
    script='action_mode_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(archive)],'ACTION MODE: 0 errors / 46 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','scripts/action_mode.gd','scripts/chase_navigation.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/action_mode.gd')==(root/'scripts/action_mode.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'ACTION STANDALONE: 0 errors / 29 checks',standalone)
    run(['--quit-after','20'],project=standalone)
print('R27 QUALITY GATE: 46 combat/mode/theme checks, 29 standalone gameplay checks, independent startup.')

# R28: Survival and fresh independent expedition.
assert (root/'scripts/survival_mode.gd').read_bytes()==(root/'templates/survival_mode.gd.txt').read_bytes()
with tempfile.TemporaryDirectory(prefix='hannes-r28-standalone-') as name:
    temp=pathlib.Path(name)
    archive=temp/'project.zip'
    script='survival_mode_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(archive)],'SURVIVAL MODE: 0 errors / 55 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','scripts/survival_mode.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/survival_mode.gd')==(root/'scripts/survival_mode.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'SURVIVAL STANDALONE: 0 errors / 38 checks',standalone)
    run(['--quit-after','20'],project=standalone)
print('R28 QUALITY GATE: 55 survival/mode/theme checks, 38 standalone gameplay checks, independent startup.')

# R29: Exploration, terrain map and independent survey.
assert (root/'scripts/exploration_mode.gd').read_bytes()==(root/'templates/exploration_mode.gd.txt').read_bytes()
with tempfile.TemporaryDirectory(prefix='hannes-r29-standalone-') as name:
    temp=pathlib.Path(name)
    archive=temp/'project.zip'
    script='exploration_mode_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(archive)],'EXPLORATION MODE: 0 errors / 60 checks')
    standalone=temp/'standalone';standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd','scripts/exploration_mode.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'})
        assert z.read('scripts/exploration_mode.gd')==(root/'scripts/exploration_mode.gd').read_bytes()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'EXPLORATION STANDALONE: 0 errors / 42 checks',standalone)
    run(['--quit-after','20'],project=standalone)
print('R29 QUALITY GATE: 60 exploration/map/mode/theme checks, 42 standalone gameplay checks, independent startup.')

# R30: rules are stateful, world-local and transactionally authored. Each
# configured mode must run from its independent exported ZIP with no editor.
with tempfile.TemporaryDirectory(prefix='hannes-r30-rules-') as name:
    temp=pathlib.Path(name)
    script='game_mode_studio_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(temp),str(root/'fixtures/studio-neutral-anchors.zip')],'GAME MODE STUDIO: 0 errors / 76 checks')
    for mode,count in [('horror',7),('action',9),('survival',10),('exploration',7)]:
        standalone=temp/mode;standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert {i.filename for i in z.infolist() if not i.is_dir()}==with_script_uids({'project.godot','scripts/walker.gd','scripts/footstep_player.gd','scripts/vegetation_batch.gd',f'scripts/{mode}_mode.gd','world.scn','LICENSE','README.md','HANNES-MODELS.txt'} | ({'scripts/chase_navigation.gd'} if mode in ('horror','action') else set()))
            assert z.read(f'scripts/{mode}_mode.gd')==(root/'scripts'/f'{mode}_mode.gd').read_bytes()
            assert b'Configured game rules (embedded in the mission)' in z.read('README.md')
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'RULES STANDALONE {mode}: 0 errors / {count} checks',standalone)
        run(['--quit-after','20'],project=standalone)
print('R30 QUALITY GATE: 76 rule studio checks, 33 configured standalone checks, four independent startups.')

# R31: unified navigation, dialogs, draft isolation, geometry and bare-world packs.
run(['--script','tests/navigation_smoke.gd','--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(root/'fixtures/studio-neutral-anchors.zip'),str(root/'fixtures/studio-world.zip')],'R77 NAVIGATION: 0 errors / 56 checks')
print('R77 QUALITY GATE: 56 navigation, transaction, layout and bare-world pack checks.')

# R32: actual environment controls, world-local persistence and portable skies.
with tempfile.TemporaryDirectory(prefix='hannes-r32-environment-') as name:
    temp=pathlib.Path(name)
    script='environment_studio_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(temp),str(root/'fixtures/studio-neutral-anchors.zip')],'R32 ENVIRONMENT: 0 errors / 75 checks')
    for mode in ('experiment','horror','action','survival','exploration'):
        standalone=temp/mode;standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'world.scn' in z.namelist()
            assert not any(n.startswith('hannes_environment/') for n in z.namelist())
            assert b'All material textures, skies and enabled audio are embedded' in z.read('README.md')
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'R32 ATMOSPHERE STANDALONE {mode}: 0 errors / 7 checks',standalone)
        run(['--quit-after','20'],project=standalone)
print('R32 QUALITY GATE: 75 environment studio checks, 35 standalone atmosphere checks, five independent startups.')

# R33: mode profiles, transactional nested environment authoring and exports.
with tempfile.TemporaryDirectory(prefix='hannes-r33-mode-atmospheres-') as name:
    temp=pathlib.Path(name)
    script='mode_atmospheres_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(temp),str(root/'fixtures/studio-neutral-anchors.zip')],'R33 MODE ATMOSPHERES: 0 errors / 58 checks')
    for mode in ('experiment','horror','horror-world','action','survival','exploration'):
        standalone=temp/mode;standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'world.scn' in z.namelist()
            assert not any(n.startswith('hannes_environment/') for n in z.namelist())
            assert b'All material textures, skies and enabled audio are embedded' in z.read('README.md')
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'R33 STANDALONE {mode}: 0 errors / 5 checks',standalone)
        run(['--quit-after','20'],project=standalone)
print('R33 QUALITY GATE: 58 mode atmosphere checks, 30 standalone checks, six independent startups.')

with tempfile.TemporaryDirectory(prefix='hannes-r81-preferences-') as name:
    run(['--script','tests/preferences_smoke.gd','--',str(root/'fixtures/studio-neutral-anchors.zip'),name],'R81 PREFERENCES: 0 errors / 36 checks')

# R34: actual audio controls, loop resources, transactional mix and standalone.
with tempfile.TemporaryDirectory(prefix='hannes-r34-audio-studio-') as name:
    temp=pathlib.Path(name)
    script='audio_studio_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(temp),str(root/'fixtures/studio-neutral-anchors.zip')],'R34 AUDIO STUDIO: 0 errors / 78 checks')
    for mode in ('experiment','horror','action','survival','exploration'):
        standalone=temp/mode;standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'world.scn' in z.namelist()
            assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
            assert b'All material textures, skies and enabled audio are embedded' in z.read('README.md')
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'R34 AUDIO STANDALONE {mode}: 0 errors / 5 checks',standalone)
print('R34 QUALITY GATE: 78 audio studio checks, 25 portable audio checks, five independent main-scene startups with graceful audio shutdown.')

# R35: spatial water geometry, native loop, migration, and portable 3D player.
with tempfile.TemporaryDirectory(prefix='hannes-r35-spatial-water-') as name:
    temp=pathlib.Path(name); script='spatial_water_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-water.zip'),str(root/'fixtures/studio-lakes.zip'),str(root/'fixtures/studio-world.zip'),str(temp)],'R35 SPATIAL WATER: 0 errors / 46 checks')
    for mode in ('experiment','horror'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'scripts/spatial_water_player.gd' in z.namelist()
            assert z.read('scripts/spatial_water_player.gd')==(root/'scripts/spatial_water_player.gd').read_bytes()
            assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'R35 SPATIAL STANDALONE {mode}: 0 errors / 6 checks',standalone)
print('R35 QUALITY GATE: 46 spatial-water checks, 12 independently started portable audio checks.')

# R35.1: independently verify the bird layer's actual silent intervals.
run(['--script','tests/woodland_pauses_smoke.gd'],'R35.1 WOODLAND: 0 errors / 15 checks')

# R36: actual locomotion, surface contact, new mix migration and portable audio.
with tempfile.TemporaryDirectory(prefix='hannes-r36-footsteps-') as name:
    temp=pathlib.Path(name); script='footsteps_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(root/'fixtures/studio-neutral-anchors.zip'),str(temp)],'R36 FOOTSTEPS: 0 errors / 57 checks')
    for mode in ('experiment','horror'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert 'scripts/footstep_player.gd' in z.namelist()
            assert z.read('scripts/footstep_player.gd')==(root/'scripts/footstep_player.gd').read_bytes()
            assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'R36 FOOTSTEPS STANDALONE {mode}: 0 errors / 7 checks',standalone)
print('R36 QUALITY GATE: 57 footstep checks, 14 independent portable checks.')

# R37: real event hooks, independent game/enemy mixes, bounded voices and all exports.
with tempfile.TemporaryDirectory(prefix='hannes-r37-events-') as name:
    temp=pathlib.Path(name); script='event_audio_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(root/'fixtures/studio-neutral-anchors.zip'),str(temp)],'R37 EVENT AUDIO: 0 errors / 85 checks')
    with zipfile.ZipFile(temp/'silent.zip') as z:
        assert 'scripts/event_audio.gd' not in z.namelist()
    for mode in ('experiment','horror','action','survival','exploration'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert z.read('scripts/event_audio.gd')==(root/'scripts/event_audio.gd').read_bytes()
            assert not any(n.startswith('hannes_audio/') or 'audio_mixer.gd' in n for n in z.namelist())
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'R37 EVENT STANDALONE {mode}: 0 errors / 6 checks',standalone)
print('R37 QUALITY GATE: 85 event audio checks, 30 independent portable checks.')

with tempfile.TemporaryDirectory(prefix="hannes-r87-collection-") as name:
    temp=pathlib.Path(name)
    run(["--script",root/"tests/collection_smoke.gd","--",root/"docs/examples/themes",root/"fixtures",temp],"R87 COLLECTION: 0 errors / 405 checks")
    for theme in ("deadwood","rust-county","sunny-shores"):
        with zipfile.ZipFile(temp/(theme+".hannesworld")) as archive:
            assert archive.testzip() is None
            assert archive.read("pack-"+theme+".hannespack")== (root/"docs/examples/themes"/(theme.title()+".hannespack")).read_bytes()
        with zipfile.ZipFile(temp/(theme+".zip")) as archive:
            assert archive.testzip() is None
            assert theme.title().replace("-"," ").encode() in archive.read("ASSET-PACK-NOTICES.txt")

with tempfile.TemporaryDirectory(prefix="hannes-r86-themes-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/themes_smoke.gd"
    inputs=["--script",script,"--",root/"docs/examples/themes",root/"fixtures",temp]
    run(inputs,"R86 THEMES: 0 errors / 85 checks")
    standalone=temp/"standalone"
    with zipfile.ZipFile(temp/"play.zip") as z:
        assert z.testzip() is None
        assert z.read("scripts/world_events.gd")== (root/"scripts/world_events.gd").read_bytes()
        z.extractall(standalone)
    run(["--script",script,"--","standalone"],"R86 THEMES: 0 errors / 4 checks",standalone)

with tempfile.TemporaryDirectory(prefix="hannes-r85-events-ui-") as name:
    temp=pathlib.Path(name)
    run(["--script",root/"tests/events_ui_smoke.gd","--",root/"fixtures/studio-neutral-anchors.zip",temp],"R85 EVENTS UI: 0 errors / 22 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r84-devices-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/devices_smoke.gd"
    assert (root/"templates/event_devices.gd.txt").read_bytes()==(root/"scripts/event_devices.gd").read_bytes()
    run(["--script",script,"--",root/"fixtures/studio-neutral-anchors.zip",temp],"R84 DEVICES: 0 errors / 191 checks")
    for mode in ("horror","action","survival","exploration","ridge"):
        standalone=temp/mode
        with zipfile.ZipFile(temp/(mode+".zip")) as z:
            assert z.testzip() is None
            assert z.read("scripts/event_devices.gd")==(root/"scripts/event_devices.gd").read_bytes()
            assert not {"scripts/object_placement.gd","scripts/event_editor.gd","scripts/event_zone_map.gd","scripts/terrain_map.gd"}.intersection(z.namelist())
            z.extractall(standalone)
        run(["--script",script,"--","standalone",mode],"R84 DEVICES: 0 errors / 19 checks",standalone)

with tempfile.TemporaryDirectory(prefix="hannes-r83-zones-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/event_zones_smoke.gd"
    assert (root/"templates/world_events.gd.txt").read_bytes()==(root/"scripts/world_events.gd").read_bytes()
    run(["--script",script,"--",root/"fixtures/studio-neutral-anchors.zip",temp],"R83 EVENT ZONES: 0 errors / 132 checks")
    for mode in ("horror","action","survival","exploration","ridge"):
        standalone=temp/mode
        with zipfile.ZipFile(temp/(mode+".zip")) as z:
            assert z.testzip() is None
            assert z.read("scripts/world_events.gd")==(root/"scripts/world_events.gd").read_bytes()
            assert not {"scripts/event_editor.gd","scripts/event_zone_map.gd","scripts/terrain_map.gd"}.intersection(z.namelist())
            z.extractall(standalone)
        run(["--script",script,"--","standalone",mode],"R83 EVENT ZONES: 0 errors / 10 checks",standalone)

with tempfile.TemporaryDirectory(prefix="hannes-r82-events-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/world_events_smoke.gd"
    assert (root/"templates/world_events.gd.txt").read_bytes()==(root/"scripts/world_events.gd").read_bytes()
    run(["--script",script,"--",root/"fixtures/studio-neutral-anchors.zip",temp],"R82 WORLD EVENTS: 0 errors / 115 checks")
    for mode in ("horror","action","survival","exploration","ridge"):
        standalone=temp/mode
        with zipfile.ZipFile(temp/(mode+".zip")) as z:
            assert z.testzip() is None
            assert z.read("scripts/world_events.gd")==(root/"scripts/world_events.gd").read_bytes()
            assert "scripts/event_editor.gd" not in z.namelist()
            z.extractall(standalone)
        run(["--script",script,"--","standalone",mode],"R82 WORLD EVENTS: 0 errors / 13 checks",standalone)

with tempfile.TemporaryDirectory(prefix="hannes-r80-mission-tools-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/mission_tools_smoke.gd"
    run(["--script",script,"--",root/"fixtures/studio-neutral-anchors.zip",temp],"R80 MISSION TOOLS: 0 errors / 83 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r72-missions-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/mission_designer_smoke.gd"
    run(["--script",script,"--",root/"fixtures/studio-neutral-anchors.zip",temp],"R72 MISSION DESIGNER: 0 errors / 78 checks")
    for kind,count in [("horror",10),("action",12),("survival",8),("exploration",7)]:
        with zipfile.ZipFile(temp/(kind+".zip")) as z:
            assert z.testzip() is None
            assert "scripts/mission_designer.gd" not in z.namelist()
            assert z.read("scripts/mission_sequence.gd")==(root/"scripts/mission_sequence.gd").read_bytes()
            z.extractall(temp/kind)
        run(["--script",script,"--","standalone",kind],f"R72 MISSION DESIGNER: 0 errors / {count} checks",temp/kind)

with tempfile.TemporaryDirectory(prefix="hannes-r71-anchors-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/gameplay_anchors_smoke.gd"
    run(["--script",script,"--",root/"fixtures/studio-neutral-anchors.zip",temp],"R71 GAMEPLAY ANCHORS: 0 errors / 59 checks")
    for kind,count in [("horror",6),("action",5),("survival",2),("exploration",3)]:
        with zipfile.ZipFile(temp/(kind+".zip")) as z:
            assert z.testzip() is None
            assert "scripts/gameplay_anchor_panel.gd" not in z.namelist()
            z.extractall(temp/kind)
        run(["--script",script,"--","standalone",kind],f"R71 GAMEPLAY ANCHORS: 0 errors / {count} checks",temp/kind)

with tempfile.TemporaryDirectory(prefix="hannes-r70-enemy-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/enemy_audio_smoke.gd"
    run(["--script",script,"--",root/"fixtures/studio-neutral-anchors.zip",root/"hannes_audio/events/pickup.wav",temp],"R70 ENEMY AUDIO: 0 errors / 30 checks")
    with zipfile.ZipFile(temp/"mix.zip") as z:
        assert z.read("scripts/event_audio.gd")== (root/"scripts/event_audio.gd").read_bytes()
        z.extractall(temp/"standalone")
    run(["--script",script,"--","standalone"],"R70 ENEMY AUDIO: 0 errors / 16 checks",temp/"standalone")

# R38: per-world custom WAV replacements, draft rollback and embedded independent exports.
with tempfile.TemporaryDirectory(prefix='hannes-r38-sounds-') as name:
    temp=pathlib.Path(name); script='sound_library_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(root/'fixtures/studio-neutral-anchors.zip'),str(temp)],'R38 SOUND LIBRARY: 0 errors / 42 checks')
    for mode in ('experiment','action'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert not any(n.startswith('hannes_audio/') or 'sound_library' in n or 'audio_mixer.gd' in n or n.endswith('.wav') for n in z.namelist())
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'R38 SOUND STANDALONE {mode}: 0 errors / 4 checks',standalone)
print('R38 QUALITY GATE: 42 sound-library checks, 8 independent portable checks.')

# R39: actual basal geometry on a diagonal Studio slope and independent export.
with tempfile.TemporaryDirectory(prefix='hannes-r39-grounding-') as name:
    temp=pathlib.Path(name); script='vegetation_grounding_smoke.gd'; archive=temp/'project.zip'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-grounding-slope.zip'),str(archive)],'R39 GROUNDING: 0 errors / 22 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/vegetation_batch.gd' in z.namelist()
        assert 'scripts/vegetation_grounding.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'R39 STANDALONE: 0 errors / 3 checks',standalone)
print('R39 QUALITY GATE: 22 ground-contact checks and 3 independent portable geometry checks.')

# R40: deterministic calibration, cancellation/rollback, exact common placements,
# saved rendering choice and portable world. Real GPU timing is not claimed.
with tempfile.TemporaryDirectory(prefix='hannes-r40-performance-') as name:
    temp=pathlib.Path(name); script='auto_performance_smoke.gd'; archive=temp/'project.zip'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-grounding-slope.zip'),str(archive)],'R40 AUTO PERFORMANCE: 0 errors / 33 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/vegetation_batch.gd' in z.namelist()
        assert 'scripts/auto_performance.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'R40 STANDALONE: 0 errors / 2 checks',standalone)
print('R40 QUALITY GATE: 33 calibration, rollback, persistence and parity checks; 2 independent portable checks.')
run(['--max-fps','60','--script','tests/auto_performance_clock.gd'],'R40 CLOCK: 2/2')

# R41: physical world resizing, transactional rollback, local persistence,
# existing optimizer parity on stretched geometry and independent export.
with tempfile.TemporaryDirectory(prefix='hannes-r41-world-size-') as name:
    temp=pathlib.Path(name); script='world_scale_smoke.gd'; archive=temp/'project.zip'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(root/'fixtures/studio-neutral-anchors.zip'),str(archive)],'R41 WORLD SIZE: 0 errors / 29 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/world_scale.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'R41 STANDALONE: 0 errors / 3 checks',standalone)
print('R41 QUALITY GATE: 29 world size checks and 3 independent portable checks.')

# R42: independent terrain relief, physical water and collision, persistence,
# height-induced placement rollback and portable scaled scene.
with tempfile.TemporaryDirectory(prefix='hannes-r42-world-height-') as name:
    temp=pathlib.Path(name); script='world_height_smoke.gd'; archive=temp/'project.zip'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(root/'fixtures/studio-neutral-anchors.zip'),str(archive)],'R42 WORLD HEIGHT: 0 errors / 37 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/world_scale.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'R42 STANDALONE: 0 errors / 6 checks',standalone)
print('R42 QUALITY GATE: 37 world height checks and 6 independent portable checks.')

# R43: area-aware bounded vegetation, exact renderer parity and portable scene.
with tempfile.TemporaryDirectory(prefix='hannes-r43-vegetation-area-') as name:
    temp=pathlib.Path(name); script='vegetation_area_smoke.gd'; archive=temp/'project.zip'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-controlled-vegetation.zip'),str(archive)],'R43 VEGETATION AREA: 0 errors / 28 checks')
    standalone=temp/'standalone'; standalone.mkdir()
    with zipfile.ZipFile(archive) as z:
        assert 'scripts/vegetation_layout.gd' not in z.namelist()
        z.extractall(standalone)
    shutil.copy(root/'tests'/script,standalone/'verify.gd')
    run(['--editor','--import','--quit'],project=standalone)
    run(['--script','verify.gd','--','standalone'],'R43 STANDALONE: 0 errors / 3 checks',standalone)
print('R43 QUALITY GATE: 28 vegetation area checks and 3 independent portable checks.')


with tempfile.TemporaryDirectory(prefix="hannes-r69-senses-") as name:
    temp=pathlib.Path(name)
    script=root/"tests/zombie_senses_smoke.gd"
    run(["--script",script,"--",root/"fixtures/studio-neutral-anchors.zip",temp],"R69 SENSES: 0 errors / 33 checks")
    with zipfile.ZipFile(temp/"tracking.zip") as z:
        assert z.read("scripts/action_mode.gd")== (root/"scripts/action_mode.gd").read_bytes()
        z.extractall(temp/"standalone")
    run(["--script",script,"--","standalone"],"R69 EXPORTED SENSES: 0 errors / 24 checks",temp/"standalone")

# R44: dynamic chase on a real enlarged 64-chunk world; independent exports.
assert (root/'scripts/chase_navigation.gd').read_bytes()==(root/'templates/chase_navigation.gd.txt').read_bytes()
with tempfile.TemporaryDirectory(prefix='hannes-r44-chase-') as name:
    temp=pathlib.Path(name); script='chase_navigation_smoke.gd'
    run(['--script','tests/'+script,'--',str(root/'fixtures/studio-neutral-anchors.zip'),str(root/'fixtures/studio-controlled-vegetation.zip'),str(temp)],'R44 CHASE NAVIGATION: 0 errors / 41 checks')
    for mode in ('action','horror'):
        standalone=temp/mode; standalone.mkdir()
        with zipfile.ZipFile(temp/(mode+'.zip')) as z:
            assert z.read('scripts/chase_navigation.gd')==(root/'scripts/chase_navigation.gd').read_bytes()
            assert 'scripts/horror_planner.gd' not in z.namelist()
            z.extractall(standalone)
        shutil.copy(root/'tests'/script,standalone/'verify.gd')
        run(['--editor','--import','--quit'],project=standalone)
        run(['--script','verify.gd','--','standalone',mode],f'R44 STANDALONE {mode}: 0 errors / 12 checks',standalone)
print('R44 QUALITY GATE: 41 chase checks and 24 independent chase checks.')

# R46 fresh-world defaults and saved preference compatibility.
run(["--script","tests/starter_world_smoke.gd","--",str(root/"fixtures")],"R46 STARTER WORLD: 21/21 passed")
run(["--script","tests/map_size_navigation_smoke.gd","--",str(root/"fixtures/studio-neutral-anchors.zip")],"R58 MAP SIZE NAVIGATION: 34/34 passed")
run(["--script","tests/simplified_assets_smoke.gd","--",str(root/"fixtures")],"R78 SIMPLIFIED ASSETS: 36/36 passed")

run(["--script","tests/terrain_shadows_smoke.gd","--",str(root/"fixtures/studio-neutral-anchors.zip")],"R67 SHADOW COVERAGE: 42/42 passed")

run(["--script","tests/game_modes_menu_smoke.gd","--",str(root/"fixtures/studio-controlled-vegetation.zip")],"R79 GAME MODES: 81/81 passed")
run(["--script","tests/game_mode_studio_layout.gd","--",str(root/"fixtures/studio-controlled-vegetation.zip")],"MODE STUDIO GEOMETRY: 0 errors")

# R52: actual Studio per-chunk PBR archive, including legacy model limit.
run(["--script","tests/chunk_textures_smoke.gd","--",str(root/"fixtures/studio-chunk-textures.zip")],"CHUNK TEXTURES: 0 errors")

# R53: device-local settings, all modes and transactional menu behavior.
run(["--script","tests/graphics_smoke.gd","--",str(root/"fixtures/studio-controlled-vegetation.zip")],"R53 GRAPHICS: 0 errors / 47 checks")

# R54: six independently opened and launched projects, including R52 PBR chunks.
subprocess.run([sys.executable,str(root/"tools/verify_portable_projects.py")],check=True)

# R55: the editor action layout is a shared contract, with real transactions.
run(["--script","tests/editor_actions_smoke.gd","--",str(root/"fixtures/studio-controlled-vegetation.zip")],"R55 EDITOR ACTIONS: 0 errors / 89 checks")

run(["--script","tests/editor_guard_smoke.gd","--",str(root/"fixtures/studio-controlled-vegetation.zip")],"R56 EDITOR GUARD: 0 errors / 29 checks")

# R57: pack actions, search, preview, discard and real-file round trip.
run(["--script","tests/asset_workflow_smoke.gd","--",str(root/"fixtures")],"R68 ASSET WORKFLOW: 0 errors / 55 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r73-packs-") as name:
    run(["--script","tests/pack_changes_smoke.gd","--",str(root/"fixtures"),name],"R73 PACK CHANGES: 0 errors / 28 checks")

with tempfile.TemporaryDirectory(prefix="hannes-r74-ridge-") as name:
    run(["--script","tests/ridge_smoke.gd","--",str(root/"fixtures/studio-neutral-anchors.zip"),name],"R74 SIGNAL RIDGE: 0 errors / 32 checks")
    standalone=pathlib.Path(name)/"export"
    with zipfile.ZipFile(pathlib.Path(name)/"ridge.zip") as archive:
        archive.extractall(standalone)
    run(["--script",str(root/"tests/ridge_smoke.gd"),"--","standalone"],"R74 SIGNAL RIDGE: 0 errors / 22 checks",standalone)

with tempfile.TemporaryDirectory(prefix="hannes-r75-shuttle-") as name:
    run(["--script","tests/shuttle_smoke.gd","--",str(root/"fixtures/studio-neutral-anchors.zip"),name],"R75 SHUTTLE: 0 errors / 46 checks")
    standalone=pathlib.Path(name)/"export"
    with zipfile.ZipFile(pathlib.Path(name)/"shuttle.zip") as archive:
        archive.extractall(standalone)
    run(["--script",str(root/"tests/shuttle_smoke.gd"),"--","standalone"],"R75 SHUTTLE: 0 errors / 18 checks",standalone)

with tempfile.TemporaryDirectory(prefix="hannes-r89-preview-") as name:
    run(["--script","tests/asset_preview_smoke.gd","--",root/"fixtures",root/"docs/examples/themes",name],"R89 ASSET PREVIEW: 0 errors / 25 checks")
