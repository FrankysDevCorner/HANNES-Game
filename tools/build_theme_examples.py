"""Generate two original, single-surface HANNES v2 model sets. Python 3 + NumPy."""
import base64, json, struct
from math import sin, cos, tau, pi
from pathlib import Path
from random import Random
import numpy as np

ROOT=Path(__file__).resolve().parents[1]/"docs/examples/themes"
ROOT.mkdir(exist_ok=True,parents=True)
V=lambda x:np.asarray(x,dtype=float)
def unit(v): return v/np.linalg.norm(v)
def polar(a):return V([cos(a),0,sin(a)])
def color(hexcode):
    c=V(list(bytes.fromhex(hexcode)))/255
    return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def face(a,b,c,mat,center=None):
    a,b,c=map(V,(a,b,c))
    n=np.cross(b-a,c-a)
    if np.linalg.norm(n)<1e-8:return
    if center is not None and np.dot(n,(a+b+c)/3-center)<0:
        b,c=c,b
        n=-n
    value=palette[mat]*rng.uniform(.96,1.04)
    vertices.extend([(p,unit(n),value) for p in (a,b,c)])
def poly(points,mat,center):
    for i in range(1,len(points)-1):face(points[0],points[i],points[i+1],mat,center)
def solid(a,b,base,top,mat,n=6,rot=0,jitter=0):
    a,b=V(a),V(b)
    axis=unit(b-a)
    x=unit(np.cross(axis,[1,0,0] if abs(axis[0])<.9 else [0,1,0]))
    y=np.cross(axis,x)
    def ring(o,r):
        return [o+(x*cos(t)+y*sin(t))*r*(1+rng.uniform(-jitter,jitter)) for t in (tau*i/n+rot for i in range(n))]
    A,B=ring(a,base),ring(b,top)
    m=(a+b)/2
    poly(A,mat,m);poly(B,mat,m)
    for i in range(n):poly([A[i-1],A[i],B[i],B[i-1]],mat,m)
def box(pos,sz,mat,yaw=0):
    o=V(pos)
    x=polar(yaw)*sz[0]/2;y=V([0,sz[1]/2,0]);z=polar(yaw+pi/2)*sz[2]/2
    for a,b,c in [(x,y,z),(y,z,x),(z,x,y)]:
        for sign in (-1,1):
            poly([o+a*sign-b-c,o+a*sign+b-c,o+a*sign+b+c,o+a*sign-b+c],mat,o)
def stone(pos,r,mat,n=7):
    o=V(pos);v=V(r)
    lo=[o+v*(polar(i*tau/n)*rng.uniform(.70,.98)+[0,-.55,0]) for i in range(n)]
    mid=[o+v*(polar((i+.25)*tau/n)*rng.uniform(.82,1.12)+[0,rng.uniform(-.17,.23),0]) for i in range(n)]
    hi=[o+v*(polar(i*tau/n)*rng.uniform(.35,.68)+[.09,rng.uniform(.52,.84),.11]) for i in range(n)]
    for i in range(n):
        for a,b in [(lo,mid),(mid,hi)]:poly([a[i-1],a[i],b[i],b[i-1]],mat,o)
        face(lo[i-1],lo[i],o-v*[0,.74,0],mat,o)
        face(hi[i-1],hi[i],o+v*[.08,1,.04],mat,o)
def spike(o,r,h,t,mat):
    p=V(o);b=p+polar(t)*h*.18+[0,h*.75,0]
    solid(p,b,r,r*.79,mat,5,t)
    solid(b,b+polar(t)*h*.06+[0,h*.25,0],r*.79,0,'glow',5,t)
def frond(p,t,length,width,rise,mat):
    d=polar(t);w=polar(t+pi/2)*width
    m=p+d*length*.55+[0,rise,0];tip=p+d*length+[0,rise*.52,0]
    for v in [-w,w]:
        k=m+v-[0,width*.5,0]
        face(p,m,k,mat);face(m,tip,k,mat)
def flora(kind,alt):
    if kind=='Trees':
        solid([0,0,0],[.12,3,0],.25,.12,'bark',7)
        for i in range(6):
            t=i*2.39
            end=polar(t)*(1.23 if i<5 else .12)+[0,2.95+i*.36,0]
            solid([.05,1.45+i*.29,0],end,.133,.066,'bark',5)
            if ice:spike(end-[0,.4,0],.82,1.65+i*.15,t,'leaf' if i%2 else 'mid')
            else:stone(end,[1.34,1.28,1.3],'leaf' if i%2 else 'mid')
    elif kind=='Conifers':
        solid([0,0,0],[0,5,0],.21,.08,'bark')
        for i in range(5):
            r=1.48-i*.218
            solid([0,1.1+i*.89,0],[.04,3.55+i*.82,0],r,.0,['pine','pine','leaf','leaf','mid'][i],6 if ice else 9,i*.63,.085)
    elif kind=='Dead trees':
        p=V([0,0,0])
        for i in range(5):
            q=p+V([(-1)**i*.19,1,.09])
            solid(p,q,.24-i*.044,.196-i*.045,'bark',6)
            if i:
                for t in [i*2.32,i*2.32+2.84]:
                    b=p+polar(t)*(1.1-i*.11)+[0,.62,0];d=b+polar(t+.35)*.48+[0,.72,0]
                    solid(p,b,.12,.068,'bark',5);solid(b,d,.068,.025,'wood',5)
                    solid(b,b+polar(t-.8)*.72+[0,.3,0],.045,.012,'wood',4)
                    if ice:spike(d,.12,.47,t,'mid')
            p=q
    elif kind=='Palms':
        for i in range(9):solid([i*.08,i*.46,0],[i*.08+.08,i*.46+.46,0],.24-.008*i,.19-.008*i,'wood' if i%3==0 else 'bark')
        for i in range(15):frond(V([.72,4.14,0]),i*2.4,2.45-i*.064,.44,-.62+i*.15,'pine' if i<6 else 'mid')
    elif kind=='Grass':
        for i in range(13 if alt else 9):
            t=i*2.4
            p=polar(t)*rng.uniform(.015,.205)
            w=polar(t+1.57)*rng.uniform(.018,.04)
            b=p+polar(t)*.05+[0,rng.uniform(.09,.17),0]
            tip=p+polar(t)*rng.uniform(.08,.2)+[0,rng.uniform(.2,.37),0]
            m='mid' if i%3 else 'leaf'
            poly([p-w,p+w,b+w*.7,b-w*.7],m,None)
            face(b-w*.7,b+w*.7,tip,'tip' if i%2 else m)
    elif kind=='Rocks':
        for i in range(4 if alt else 2):
            p=polar(i*2.4)*i*.25
            if ice and alt:spike(p,.28,1.38-i*.21,i*2.4,'rock' if i%2 else 'mid')
            else:stone(p+[0,.22,0],[.86/(i+1),.59/(i+1),.58/(i+1)],'rock' if i!=1 else 'slate',6)
    elif kind in ['Bushes','Flowering bushes']:
        for i in range(7):
            p=polar(i*2.4)*(.48 if i else 0)+[0,(.59 if not i else .36),0]
            stone(p,[.57,.6,.54],'pine' if i%2 else 'leaf',5)
            if kind=='Flowering bushes':
                for off in [-.15,.12]:
                    q=p+[off,.5,off]
                    if ice:spike(q,.11,.44,i,'tip')
                    else:stone(q,[.14,.12,.13],'accent' if i%2 else 'glow',5)
    elif kind=='Plants':
        for i in range(16):frond(V([0,0,0]),2.4*i,.52-i*.022,.11,.2+i*.031,'mid' if i%2 else 'leaf')
    elif kind=='Flowers':
        for i in range(5):
            p=polar(2.4*i)*i*.064
            q=p+polar(2.4*i)*.12+[0,.54-i*.055,0]
            solid(p,q,.015,.008,'leaf',4)
            if ice:spike(q,.081,.29,i,'accent')
            else:
                stone(q,[.062,.07,.062],'glow',5)
                for k in range(5):stone(q+polar(k*tau/5)*.084,[.059,.043,.059],'accent',4)

def prop(role):
    if role in ['crate','ammo','medkit','food']:
        box([0,.42,0],[1.26,.75,.86],'shell')
        for y in [.08,.8]:box([0,y,0],[1.35,.14,.93],'ink')
        for x in [-.53,.53]:box([x,.43,0],[.129,.84,.97],'slate')
        for sign in [-1,1]:
            z=sign*.451
            box([0,.43,z],[.76,.49,.065],'ink')
            if role=='medkit':
                for a,b in [(.37,.105),(.105,.37)]:box([0,.44,z*1.08],[a,b,.054],'glow')
            elif role=='ammo':
                for x in [-.2,0,.2]:box([x,.42,z*1.08],[.09,.29,.052],'accent')
            else:
                for y in [.36,.49]:box([0,y,z*1.08],[.53 if role=='crate' else .23,.054,.04],'accent' if y>.4 else 'glow')
        if role=='food':box([0,.91,0],[.57,.082,.14],'accent')
        if role=='medkit':
            for x in [-.24,.24]:box([x,.944,0],[.077,.22,.11],'ink')
            box([0,1.04,0],[.52,.07,.11],'slate')
    elif role in ['water','battery']:
        for y,h,r,c in [(.09,.18,.36,'ink'),(.18,.61,.32,'shell'),(.48,.1,.34,'glow'),(.79,.12,.36,'ink'),(.91,.13,.21,'accent')]:
            solid([0,y,0],[0,y+h,0],r,r,c,8)
        if role=='battery':
            for x in [-.16,.16]:box([x,1.04,0],[.12,.17,.14],'metal')
        else:solid([0,1.02,0],[0,1.19,0],.17,.17,'ink',8)
    elif role=='weapon':
        box([0,.28,0],[.85,.19,.16],'ink')
        box([-.04,.38,0],[.72,.13,.19],'shell')
        box([-.255,.12,0],[.196,.31,.16],'ink')
        box([.4,.31,0],[.14,.18,.19],'slate')
        for z in [-.1,.1]:box([.07,.38,z],[.28,.046,.023],'accent')
        box([-.24,.464,0],[.13,.052,.09],'glow')
    elif role in ['wood','camp','campfire']:
        if role!='wood':
            for i in range(10):stone(polar(i*tau/10)*.65+[0,.08,0],[.23,.22,.22],'rock',5)
        for i in range(3):
            v=polar(i*1.99 if role!='wood' else 0)*.59
            p=V([0,.14+i*.11,0] if role!='wood' else [0,.14 if i!=1 else .371,(i-1)*.14])
            solid(p-v,p+v,.14,.14,'bark',7)
            for k in [-1,1]:solid(p+v*k,p+v*k*1.05,.125,.125,'wood',7)
        if role=='campfire':
            for i in range(6):spike(polar(i*2.4)*.21+[0,.33,0],.18,.49+i*.106,i,'accent')
    else:
        for y,h,r,c in [(0,.18,.48,'ink'),(.18,.14,.38,'slate'),(.32,.68,.19,'metal'),(1,.17,.32,'ink'),(1.17,.26,.26,'glow'),(1.43,.094,.32,'ink')]:
            solid([0,y,0],[0,y+h,0],r,r,c,6)
        if role=='relay':
            box([0,.71,0],[.74,.65,.56],'shell')
            for z in [.3,-.3]:
                box([0,.744,z],[.57,.44,.048],'ink')
                for i in range(3):box([.124*(i-1),.68+i*.044,z*1.11],[.07,.11+i*.079,.026],'glow')
            for x in [-.29,.29]:
                solid([x,.93,0],[x,1.92+x,0],.028,.028,'slate')
                box([x,1.92+x,0],[.073,.115,.073],'accent')
        else:
            box([.28,.89,0],[.53,.24,.055],'accent')
            if ice:spike(V([0,1.52,0]),.16,.46,0,'mid')

def glb(name):
    streams=[np.array(a,dtype='<f4') for a in zip(*vertices)]
    streams[2]=np.clip(streams[2],0,1)
    raw=b'';views=[];accessors=[]
    for i,data in enumerate(streams):
        views.append(dict(buffer=0,byteOffset=len(raw),byteLength=data.nbytes,target=34962))
        accessors.append(dict(bufferView=i,componentType=5126,count=len(data),type='VEC3',min=data.min(0).tolist(),max=data.max(0).tolist()))
        raw+=data.tobytes()
    prim=dict(attributes=dict(POSITION=0,NORMAL=1,COLOR_0=2),material=0)
    mat=dict(name='Enamel',doubleSided=True,pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.88))
    scene=dict(asset=dict(version='2.0'),scene=0,scenes=[dict(nodes=[0])],nodes=[dict(mesh=0,name=name)],meshes=[dict(primitives=[prim])],materials=[mat],accessors=accessors,bufferViews=views,buffers=[dict(byteLength=len(raw))])
    data=json.dumps(scene,separators=(',',':')).encode()
    data+=b' '*(-len(data)%4)
    content=struct.pack('<I4s',len(data),b'JSON')+data+struct.pack('<I4s',len(raw),b'BIN\0')+raw
    return base64.b64encode(struct.pack('<4sII',b'glTF',2,len(content)+12)+content).decode()
if __name__ == '__main__':
    for ice in [False,True]:
        colors=('222e39 485b65 91aaae db8f33 e7b449 ffe4a3 53453e b18154 435d4b 708046 99a854 c0ba6c 716d68' if not ice else
                '142239 354461 97b7c8 346782 f29a62 91fbec 3e4159 787797 2a5363 327487 5aaeac 85d3bc 525b74')
        palette=dict(zip('ink slate metal shell accent glow bark wood pine leaf mid tip rock'.split(),map(color,colors.split())))
        rng=Random(139 if ice else 51)
        name='Frost Relay' if ice else 'Ember Vale'
        pack=dict(format='hannes-asset-pack',version=2,id=name.lower().replace(' ','-'),name=name,style='Polar outpost / teal, slate and ice' if ice else 'Woodland station / ochre, moss and charcoal',author='HANNES Game',license='MIT',notice='Original HANNES Game theme meshes. Distributed under the MIT license included with HANNES Game.',models=[],vegetation={},replacements={},roles={})
        def add(key,size,cat='Props'):
            asset=key.replace(' ','-').lower()
            pack['models'].append(dict(id=asset,name=key,category=cat,size_m=size,size_axis='longest' if cat in ['Props','Rocks'] else 'height',collision='trunk' if cat in ['Trees','Conifers','Dead trees','Palms'] else ('static' if key=='Supply chest' else 'none'),glb=glb(asset)))
            return 'local:'+asset
        for kind,label,size in [('Trees','Canopy',6),('Conifers','Spire pine',7),('Dead trees','Snag',5.4),('Palms','Fan palm',5),('Grass','Sedge',.34),('Rocks','Outcrop',1.45),('Bushes','Thicket',1.12),('Flowering bushes','Blooming thicket',1.18),('Plants','Fan leaves',.59),('Flowers','Star flower',.61)]:
            refs=[]
            for v in range(2 if kind in ['Grass','Rocks'] else 1):
                vertices=[];flora(kind,v)
                refs.append(add(label+(' cluster' if v else ''),size*(.84 if v else 1),kind))
            pack['vegetation'][kind]=refs
        for role,label,size in [('crate','Supply chest',1.18),('battery','Power cell',.24),('ammo','Ammo tin',.39),('food','Rations',.3),('water','Canteen',.31),('medkit','First aid',.42),('weapon','Sidearm',.33),('wood','Log bundle',.8),('camp','Fire pit',1.5),('campfire','Lit fire pit',1.5),('relay','Transmitter',1.65),('survey_marker','Trail beacon',1.42)]:
            vertices=[];prop(role)
            pack['replacements' if role=='crate' else 'roles'][role]=add(label,size)
        # Neutral catalog anchors follow the pack just like the matching pickups.
        for slot,base in zip(('battery','ammo','food','water','medkit','weapon','wood','camp','campfire','relay','survey_marker'),
                             ('battery_big','matchbox','can_closed','water_bottle_1','first_aid_kit','pistol_1','wood_log','bonfire','bonfire_fire','radio','compass_open')):
            pack['replacements']['survival.'+base]=pack['roles'][slot]
        path=ROOT/(name.replace(' ','-')+'.hannespack')
        path.write_text(json.dumps(pack,separators=(',',':')),encoding='utf-8')
        print(path.name,len(pack['models']),path.stat().st_size)
