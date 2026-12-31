"""Build the single-threaded Godot Web runtime for Studio (no editor add-on).
Install the Godot 4.8 matching export templates first, then run:
    python tools/build_web.py
The runtime is installed only in this Game project's web-runtime directory.
"""
import argparse
import json
import re
import pathlib
import shutil
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--godot', default=shutil.which('godot') or shutil.which('godot4'))
args = parser.parse_args()
if not args.godot:
    parser.error('Godot 4.8 is required')
output = ROOT / 'web-runtime'
command = [args.godot, '--headless', '--path', str(ROOT)]
version = subprocess.check_output([args.godot, '--version'], text=True).strip()
if not version.startswith('4.8.stable.'):
    parser.error(f'Expected Godot 4.8 stable, found {version}')
subprocess.run(command + ['--editor','--import','--quit'], check=True)
with tempfile.TemporaryDirectory(prefix='hannes-web-build-') as tmp:
    build = pathlib.Path(tmp)
    subprocess.run(command + ['--export-release','Web',str(build/'index.html')], check=True)
    for name in ('index.html','index.js','index.wasm','index.pck'):
        if not (build/name).is_file() or not (build/name).stat().st_size:
            raise SystemExit(f'Missing export artifact: {name}')
    if 'studio-bridge.js' not in (build/'index.html').read_text(encoding='utf-8'):
        raise SystemExit('Missing Studio bridge script reference')
    shutil.copy2(ROOT/'web/studio-bridge.js',build)
    shutil.copytree(ROOT/'web/licenses',build/'licenses')
    version = re.search(r'^config/version="([^"]+)"$', (ROOT/'project.godot').read_text(encoding='utf-8'), re.M).group(1)
    (build/'runtime.json').write_text(json.dumps({'id':'hannes-game','version':version,'protocol':'hannes-web-play-v2','worldFormat':2,'entry':'index.html','features':['asset-placement-v1','asset-anchors-v1','game-asset-library-v1','world-edit-v1','vegetation-mix-v1','custom-glb-assets-v1','custom-building-models-v1','custom-bridge-models-v1','terrain-grass-chunks-v1','terrain-vegetation-chunks-v1','survival-horror-v1','asset-packs-v1','asset-pack-studio-v1','action-fps-v1','survival-v1','exploration-v1','signal-ridge-v1','signal-ridge-shuttle-v1','game-mode-studio-v1','studio-navigation-v1','environment-studio-v1','mode-atmospheres-v1','audio-studio-v1','spatial-water-audio-v1','footsteps-v1','event-audio-v1','sound-library-v1','vegetation-grounding-v1','auto-performance-v1','world-size-v1','world-height-v1','area-vegetation-v1','dynamic-chase-navigation-v1','saved-world-v1','terrain-chunk-textures-v1','graphics-settings-v1','portable-project-validation-v1','editor-session-v1']}, indent=2)+'\n', encoding='utf-8')
    (build/'.gdignore').touch()
    if output.exists():
        shutil.rmtree(output)
    shutil.copytree(build,output)
print(f'Web runtime built: {output}')
