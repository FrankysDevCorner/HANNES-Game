"""Optional R26 actual WASM Pack Studio authoring/download/apply smoke.
Run: python tests/browser_pack_studio.py --chromium /path/to/chromium
Not run in the current build environment (Chromium binary is absent).
Editor click positions are measured from native 1280x720 layout.
"""
import argparse, base64, functools, http.server, json, pathlib, shutil
import subprocess, tempfile, threading, zipfile
from playwright.sync_api import sync_playwright
ROOT = pathlib.Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--chromium', required=True)
args = parser.parse_args()
godot = shutil.which('godot') or shutil.which('godot4')
if not godot:
    raise SystemExit('Godot 4.8 required')
class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args): pass
    def end_headers(self):
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
        super().end_headers()
HOST = """<!doctype html><style>body{margin:0}iframe{display:block;width:1280px;height:720px;border:0}</style>
<iframe src="/game/index.html?embedded=1" allow="autoplay; fullscreen" id="game"></iframe>
<script>
window.events=[];const iframe=document.querySelector('iframe');
window.addEventListener('message',async e=>{
 if(e.source!==iframe.contentWindow||e.origin!==location.origin)return;
 window.events.push(e.data);
 if(e.data.type==='ready'){
  const bytes=await(await fetch('/world.zip')).arrayBuffer();
  iframe.contentWindow.postMessage({protocol:'hannes-web-play-v2',type:'world',id:'w',bytes},location.origin,[bytes]);
 }
});
window.exportWorld=()=>iframe.contentWindow.postMessage({protocol:'hannes-web-play-v2',type:'export',id:'export'},location.origin);
</script>"""
with tempfile.TemporaryDirectory(prefix='hannes-browser-r26-') as name, sync_playwright() as pw:
    temp = pathlib.Path(name)
    shutil.copytree(ROOT/'web-runtime', temp/'game')
    shutil.copy2(ROOT/'fixtures/studio-neutral-anchors.zip', temp/'world.zip')
    (temp/'index.html').write_text(HOST)
    with zipfile.ZipFile(ROOT/'fixtures/studio-custom-models.zip') as z:
        glb = z.read(next(n for n in z.namelist() if n.startswith('models/')))
    model_path = temp/'Browser_Module.glb'
    model_path.write_bytes(glb)
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Handler, directory=temp))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    try:
        browser = pw.chromium.launch(executable_path=args.chromium, headless=True,
           args=['--no-sandbox','--disable-dev-shm-usage','--use-angle=swiftshader','--enable-unsafe-swiftshader','--disable-gpu-sandbox'])
        page = browser.new_page(viewport={'width':1280,'height':720})
        errors = []
        page.on('pageerror', lambda e: errors.append(str(e)))
        page.goto(f'http://127.0.0.1:{srv.server_port}/')
        page.wait_for_function("window.events.some(e=>e.type==='result')", timeout=120000)
        assert page.evaluate("window.events.find(e=>e.type==='result').ok")
        page.wait_for_timeout(1000)
        page.mouse.click(100,43)
        page.wait_for_timeout(1500)
        page.mouse.click(1200,103) # Pack Studio
        page.wait_for_timeout(800)
        for coordinate, value in [((500,202),'Browser Outpost'),((270,347),'HANNES test fixture'),((950,347),'MIT'),((550,450),'Browser test geometry')]:
            page.mouse.click(*coordinate)
            page.keyboard.type(value,delay=35)
        page.mouse.click(180,90) # Models
        page.wait_for_timeout(500)
        with page.expect_file_chooser(timeout=15000) as chooser:
            page.mouse.click(1035,120)
        chooser.value.set_files([model_path])
        page.wait_for_timeout(2000)
        page.mouse.click(610,475) # collision hint
        page.keyboard.press('Down')
        page.keyboard.press('Enter')
        page.mouse.click(260,90) # Mappings
        page.wait_for_timeout(600)
        page.mouse.click(820,185)
        page.keyboard.type('Browser Module',delay=35)
        page.wait_for_timeout(500)
        page.mouse.click(820,226) # matching target
        page.mouse.click(610,554) # Use selected
        with page.expect_download(timeout=30000) as download:
            page.mouse.click(1060,670) # Export pack
        pack_path=temp/'downloaded.hannespack'
        download.value.save_as(pack_path)
        manifest=json.loads(pack_path.read_text())
        assert manifest['id']=='browser-outpost'
        assert manifest['replacements']=={'crate':'local:browser-module'}
        assert base64.b64decode(manifest['models'][0]['glb'])==glb
        page.mouse.click(1180,670) # Install & select
        page.wait_for_timeout(1500)
        page.mouse.click(1210,38) # Apply world
        page.wait_for_timeout(5000)
        page.evaluate('window.exportWorld()')
        page.wait_for_function("window.events.some(e=>e.type==='export-result')", timeout=120000)
        encoded = page.evaluate("""()=>{const e=window.events.find(e=>e.type==='export-result');if(!e.ok)throw Error(e.message);const u=new Uint8Array(e.bytes);let s='';for(let i=0;i<u.length;i+=32768)s+=String.fromCharCode(...u.subarray(i,i+32768));return btoa(s)}""")
        archive = temp/'project.zip'; archive.write_bytes(base64.b64decode(encoded))
        standalone = temp/'standalone'; standalone.mkdir()
        with zipfile.ZipFile(archive) as z:
            assert b'Browser test geometry' in z.read('ASSET-PACK-NOTICES.txt')
            z.extractall(standalone)
        (standalone/'verify.gd').write_text((ROOT/'tests/verify_pack_export.gd').read_text().replace('pack.test-pack.module','pack.browser-outpost.browser-module'))
        subprocess.run([godot,'--headless','--path',str(standalone),'--editor','--import','--quit'],check=True,capture_output=True)
        result = subprocess.run([godot,'--headless','--path',str(standalone),'--script','verify.gd'],check=True,capture_output=True,text=True)
        assert 'PACK STANDALONE: embedded model and collision verified' in result.stdout and not errors
        print('PASS: actual browser Pack Studio authoring, download, install, apply and independent export')
        browser.close()
    finally:
        srv.shutdown()
