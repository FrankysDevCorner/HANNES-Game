"""Rebuild Web PCK with Godot 4.8 and retain matching verified engine shell.

Use when official matching export templates are not locally installed.
The shell (WASM, JS, worklets, icons) must be from the same Godot build and
Web preset. For a full rebuild use tools/build_web.py.
"""
import json,pathlib,re,shutil,subprocess,tempfile
root=pathlib.Path(__file__).resolve().parents[1]
runtime=root/'web-runtime'
godot=shutil.which('godot') or shutil.which('godot4')
if not godot: raise SystemExit('Godot 4.8 required')
version=subprocess.check_output([godot,'--version'],text=True).strip()
if version!='4.8.stable.official.6b1d9928d': raise SystemExit('The retained engine shell requires Godot 4.8.stable.official.6b1d9928d')
base=[godot,'--headless','--path',str(root)]
subprocess.run(base+['--editor','--import','--quit'],check=True)
with tempfile.TemporaryDirectory() as td:
 pack=pathlib.Path(td)/'index.pck'
 subprocess.run(base+['--export-pack','Web',str(pack)],check=True)
 assert pack.stat().st_size>0
 shutil.copy2(pack,runtime/'index.pck')
html=runtime/'index.html'; text=html.read_text()
new,n=re.subn(r'("index.pck":)\d+',lambda m:m.group(1)+str((runtime/'index.pck').stat().st_size),text)
assert n==1
html.write_text(new)
version=re.search(r'^config/version="([^"]+)"$',(root/'project.godot').read_text(),re.M).group(1)
manifest=json.loads((runtime/'runtime.json').read_text())
manifest['version']=version
manifest['features']=['asset-placement-v1','asset-anchors-v1','game-asset-library-v1','world-edit-v1','vegetation-mix-v1','custom-glb-assets-v1','custom-building-models-v1','custom-bridge-models-v1','terrain-grass-chunks-v1','terrain-vegetation-chunks-v1','survival-horror-v1','asset-packs-v1','asset-pack-studio-v1','action-fps-v1','survival-v1','exploration-v1','signal-ridge-v1','signal-ridge-shuttle-v1','game-mode-studio-v1','studio-navigation-v1','environment-studio-v1','mode-atmospheres-v1','audio-studio-v1','spatial-water-audio-v1','footsteps-v1','event-audio-v1','sound-library-v1','vegetation-grounding-v1','auto-performance-v1','world-size-v1','world-height-v1','area-vegetation-v1','dynamic-chase-navigation-v1','saved-world-v1','terrain-chunk-textures-v1','graphics-settings-v1','portable-project-validation-v1','editor-session-v1']
(runtime/'runtime.json').write_text(json.dumps(manifest,indent=2)+'\n')
shutil.copy2(root/'web/studio-bridge.js',runtime/'studio-bridge.js')
print('Web PCK rebuilt:',(runtime/'index.pck').stat().st_size,'bytes')
