"""Optional R25 actual WASM file chooser/apply/export smoke.
Run: python tests/browser_asset_packs.py --chromium /path/to/chromium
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
with tempfile.TemporaryDirectory(prefix='hannes-browser-r25-') as name, sync_playwright() as pw:
    temp = pathlib.Path(name)
    shutil.copytree(ROOT/'web-runtime', temp/'game')
    shutil.copy2(ROOT/'fixtures/studio-neutral-anchors.zip', temp/'world.zip')
    (temp/'index.html').write_text(HOST)
    with zipfile.ZipFile(ROOT/'fixtures/studio-custom-models.zip') as z:
        glb = z.read(next(n for n in z.namelist() if n.startswith('models/')))
    pack = {'format':'hannes-asset-pack','version':1,'id':'test-pack','name':'Browser Test',
            'author':'HANNES test fixture','license':'MIT','notice':'Browser test geometry',
            'models':[{'id':'module','name':'Browser prop','category':'Props','size_m':2,
                       'collision':'static','glb':base64.b64encode(glb).decode()}],
            'replacements':{'crate':'local:module'}}
    pack_path = temp/'test.hannespack'
    pack_path.write_text(json.dumps(pack))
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
        with page.expect_file_chooser(timeout=15000) as chooser:
            page.mouse.click(1219,130)
        chooser.value.set_files(pack_path)
        page.wait_for_timeout(2000)
        page.mouse.click(1210,38)
        page.wait_for_timeout(5000)
        page.evaluate('window.exportWorld()')
        page.wait_for_function("window.events.some(e=>e.type==='export-result')", timeout=120000)
        encoded = page.evaluate("""()=>{const e=window.events.find(e=>e.type==='export-result');if(!e.ok)throw Error(e.message);const u=new Uint8Array(e.bytes);let s='';for(let i=0;i<u.length;i+=32768)s+=String.fromCharCode(...u.subarray(i,i+32768));return btoa(s)}""")
        archive = temp/'project.zip'; archive.write_bytes(base64.b64decode(encoded))
        standalone = temp/'standalone'; standalone.mkdir()
        with zipfile.ZipFile(archive) as z:
            assert b'Browser test geometry' in z.read('ASSET-PACK-NOTICES.txt')
            z.extractall(standalone)
        shutil.copy(ROOT/'tests/verify_pack_export.gd', standalone/'verify.gd')
        subprocess.run([godot,'--headless','--path',str(standalone),'--editor','--import','--quit'],check=True,capture_output=True)
        result = subprocess.run([godot,'--headless','--path',str(standalone),'--script','verify.gd'],check=True,capture_output=True,text=True)
        assert 'PACK STANDALONE: embedded model and collision verified' in result.stdout and not errors
        print('PASS: actual browser pack import, apply and independent export')
        browser.close()
    finally:
        srv.shutdown()
