import json, math, struct, zipfile, pathlib
root = pathlib.Path(__file__).resolve().parents[1]
n=256
for name, alternate in [('River Valley',False),('Highland Pass',True)]:
    sx,sz=(200,160) if not alternate else (180,220)
    pads=[{'center':[.22,.35],'width':12,'depth':10,'rotation':0},{'center':[.78,.65],'width':10,'depth':8,'rotation':0}]
    bridge={'a':[.43,.5],'b':[.57,.5],'width':3.5}
    def raw(u,v):
        river=.5 + (.045 if alternate else .025)*math.sin((v-.5)*8)
        d=abs(u-river)
        bank=6.0*(1-math.exp(-(d/.06)**4))
        ridge=(12 if alternate else 7)*(1-math.exp(-(d/.26)**2))*(.60+.40*math.cos(v*5+.9)**2)
        return bank+ridge+1.3*math.sin(v*7)*min(1,d/.15)
    def height(u,v):
        y=raw(u,v)
        for p in pads:
            pu,pv=p['center']; d=max(abs(u-pu)*sx-p['width']/2,abs(v-pv)*sz-p['depth']/2,0)
            a=max(0,min(1,d/5)); a=a*a*(3-2*a)
            y=raw(pu,pv)*(1-a)+y*a
        # Both landing pads levelled with a smooth transition.
        for pu,pv in (bridge['a'],bridge['b']):
            d=max(abs(u-pu)*sx-2.7,abs(v-pv)*sz-3.0,0)
            a=max(0,min(1,d/3)); a=a*a*(3-2*a)
            y=6.0*(1-a)+y*a
        return y
    m={'format':'hannes-game-world','version':1,'name':name,'terrain':{'width':n,'height':n,'size_x':sx,'size_z':sz,'height_scale':20,'height_offset':0},'spawn':[.30,.5],'spawn_yaw':-90,'buildings':pads,'bridges':[bridge]}
    out=root/'fixtures'/('highland.zip' if alternate else 'valley.zip')
    with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED) as z:
        z.writestr('world.json',json.dumps(m,indent=2))
        z.writestr('terrain.f32',struct.pack('<%df'%(n*n),*(height(x/(n-1),y/(n-1))/20 for y in range(n) for x in range(n))))

# Independent numeric 16-bit PNG fixture with all five scanline filters.
import zlib
w,h=8,5
samples=[1234+i*1279 for i in range(w*h)]
raw=b''
prev=bytes(w*2)
def paeth(a,b,c):
    p=a+b-c
    pa,pb,pc=abs(p-a),abs(p-b),abs(p-c)
    return a if pa<=pb and pa<=pc else b if pb<=pc else c
for y in range(h):
    line=struct.pack('>'+str(w)+'H',*samples[y*w:(y+1)*w])
    delta=bytearray()
    for x,v in enumerate(line):
        a=line[x-2] if x>=2 else 0
        b=prev[x]
        c=prev[x-2] if x>=2 else 0
        delta.append((v-[0,a,b,(a+b)//2,paeth(a,b,c)][y])%256)
    raw+=bytes([y])+delta
    prev=line
def chunk(kind,data):
    return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data))
(root/'fixtures/precision.png').write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,16,0,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b''))
