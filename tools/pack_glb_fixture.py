"""Pack the generated R1 example; optional authoring only."""
from pathlib import Path
import zipfile
p=Path(__file__).resolve().parents[1]/'fixtures'
with zipfile.ZipFile(p/'glb-world.zip','w',zipfile.ZIP_DEFLATED) as z:
    z.write(p/'river-glb.bin','terrain.glb')
    z.write(p/'glb-world.json','world.json')
(p/'river-glb.bin').unlink()
(p/'glb-world.json').unlink()
