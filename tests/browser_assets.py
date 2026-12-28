"""Optional actual WASM UI smoke (requires Playwright + Chromium and Godot 4.8).
Run: python tests/browser_assets.py --chromium /path/to/chromium
R25 coordinates (pack control added to inspector) measured in native control layout at 1280x720. Graphical
execution is pending on an installed Chromium. Uses a local same-origin fixture
host, actual 1280x720 canvas clicks, browser
export, and native validation of both independent projects.
"""
import argparse, base64, functools, http.server, pathlib, shutil, subprocess
import tempfile, threading, zipfile
from playwright.sync_api import sync_playwright
ROOT=pathlib.Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--chromium',required=True)
args=parser.parse_args()
godot=shutil.which('godot') or shutil.which('godot4')
if not godot: raise SystemExit('Godot 4.8 required')
class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self,*a): pass
    def end_headers(self):
        self.send_header('Cross-Origin-Opener-Policy','same-origin')
        self.send_header('Cross-Origin-Embedder-Policy','require-corp')
        super().end_headers()
HOST='''<!doctype html><style>body{margin:0}iframe{display:block;width:1280px;height:720px;border:0}</style>
<iframe src="/game/index.html?embedded=1" allow="autoplay; fullscreen" id="game"></iframe><script>
window.events=[];const iframe=document.querySelector('iframe');
window.addEventListener('message',async e=>{if(e.source!==iframe.contentWindow||e.origin!==location.origin)return;
window.events.push(e.data);if(e.data.type==='ready'){const bytes=await(await fetch('/world.zip')).arrayBuffer();
iframe.contentWindow.postMessage({protocol:'hannes-web-play-v2',type:'world',id:'w',bytes},location.origin,[bytes]);}});
window.exportWorld=()=>iframe.contentWindow.postMessage({protocol:'hannes-web-play-v2',type:'export',id:'export'},location.origin);
</script>'''
with sync_playwright() as pw:
    browser=pw.chromium.launch(executable_path=args.chromium,headless=True,args=['--no-sandbox','--disable-dev-shm-usage','--use-angle=swiftshader','--enable-unsafe-swiftshader','--disable-gpu-sandbox'])
    for fixture,script,marker in [
        ('studio-neutral-anchors.zip','game_asset_smoke.gd','GAME ASSET STANDALONE: 0 errors'),
        ('studio-controlled-vegetation.zip','stylized_forest_smoke.gd','STYLIZED FOREST STANDALONE: 0 errors'),
    ]:
        with tempfile.TemporaryDirectory(prefix='hannes-browser-r19-') as name:
            temp=pathlib.Path(name)
            shutil.copytree(ROOT/'web-runtime',temp/'game')
            shutil.copy2(ROOT/'fixtures'/fixture,temp/'world.zip')
            (temp/'index.html').write_text(HOST)
            srv=http.server.ThreadingHTTPServer(('127.0.0.1',0),functools.partial(Handler,directory=temp))
            threading.Thread(target=srv.serve_forever,daemon=True).start()
            page=browser.new_page(viewport={'width':1280,'height':720})
            errors=[]
            page.on('pageerror',lambda e: errors.append(str(e)))
            try:
                page.goto(f'http://127.0.0.1:{srv.server_port}/',wait_until='domcontentloaded')
                page.wait_for_function("window.events.some(e=>e.type==='result'&&e.id==='w')",timeout=120000)
                assert page.evaluate("window.events.find(e=>e.type==='result').ok")
                page.wait_for_timeout(1000)
                page.mouse.click(100,43);page.wait_for_timeout(1500)
                if script=='game_asset_smoke.gd':
                    for anchor,query in enumerate(['Pine Tree 5','Battery Big','Zombie','Tent']):
                        page.mouse.click(162,37);page.wait_for_timeout(500) # Overview
                        marker_xy=[(447,224),(464,304),(611,493),(622,290)][anchor]
                        page.mouse.click(*marker_xy);page.wait_for_timeout(400)
                        page.mouse.click(1080,336);page.keyboard.press('Control+a');page.keyboard.type(query,delay=70)
                        page.wait_for_timeout(1000);page.mouse.click(1080,411);page.wait_for_timeout(1000)
                else:
                    page.mouse.click(440,37);page.wait_for_timeout(700)
                    page.keyboard.press('End');page.keyboard.press('Enter');page.wait_for_timeout(1800)
                page.mouse.click(1210,38);page.wait_for_timeout(9000)
                page.evaluate('window.exportWorld()')
                page.wait_for_function("window.events.some(e=>e.type==='export-result'&&e.id==='export')",timeout=120000)
                encoded=page.evaluate("""()=>{const e=window.events.find(e=>e.type==='export-result');if(!e.ok)throw Error(e.message);const u=new Uint8Array(e.bytes);let s='';for(let i=0;i<u.length;i+=32768)s+=String.fromCharCode(...u.subarray(i,i+32768));return btoa(s)}""")
                archive=temp/'project.zip';archive.write_bytes(base64.b64decode(encoded))
                standalone=temp/'standalone';standalone.mkdir()
                with zipfile.ZipFile(archive) as z:
                    assert 'THIRD-PARTY-NOTICES.txt' in z.namelist()
                    z.extractall(standalone)
                shutil.copy(ROOT/'tests'/script,standalone/'verify.gd')
                subprocess.run([godot,'--headless','--path',str(standalone),'--editor','--import','--quit'],check=True,capture_output=True)
                result=subprocess.run([godot,'--headless','--path',str(standalone),'--script','verify.gd','--','standalone'],capture_output=True,text=True,check=True)
                assert marker in result.stdout and not errors
                print('WEB BROWSER',fixture,marker,flush=True)
            finally:
                page.close()
                srv.shutdown()
    browser.close()
