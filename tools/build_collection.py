"""Rebuild Ember Vale and three independent v2 packs. Python 3 + NumPy."""
import base64,json,struct
from math import sin,cos,tau,pi
from pathlib import Path
from random import Random
import numpy as np
import build_theme_examples as ev
from build_theme_examples import box,solid,stone,spike,polar,poly,prop,V,color,frond
root=Path(__file__).resolve().parents[1]/'hannes_assets'
styles={
'Ember Vale':'222e39 485b65 91aaae db8f33 e7b449 ffe4a3 53453e b18154 435d4b 708046 99a854 c0ba6c 716d68',
'Deadwood':'15171e 43434a 948e79 683e38 b95a43 ffc473 362a2e 796057 203330 3f4941 747657 b49c72 55525a',
'Rust County':'28262a 554642 a6a090 a44529 f8a130 ffdd8d 573a30 98573b 56442e 886031 b48448 e2b960 865241',
'Sunny Shores':'153844 266477 b4d5cb 1a9696 ff714a fce193 75503a c38953 165e51 399357 8abe48 f5dc82 b49576'}
def start(k,theme):
    global style
    style=theme
    ev.palette=dict(zip('ink slate metal shell accent glow bark wood pine leaf mid tip rock'.split(),map(color,styles[theme].split())))
    ev.palette.update(bone=color('b1c097'),rust=color('98442a'))
    ev.rng=Random(theme+'/'+k);ev.ice=False;ev.vertices=[]
def drum(y,h,r,m,t=None,x=0,z=0,n=9):
    solid([x,y,z],[x,y+h,z],r,r if t is None else t,m,n)
def grow(k,c,alt=False):
    rnd=ev.rng
    if 'maple' in k:ev.palette.update(leaf=color('a45029'),mid=color('cc782c'))
    if 'birch' in k:ev.palette.update(bark=color('c6ba96'),leaf=color('869547'))
    if k.startswith('petals'):
        for i in range(12):stone(polar(i*2.4)*rnd.uniform(.02,.36),[.056,.022,.038],'accent' if i%2 else 'glow',4)
        return
    if c=='Trees' and style=='Deadwood':
        ev.flora('Dead trees',False)
        for i in range(8):
            p=polar(i*2.4)*1.15+[0,3.8+.51*sin(i*1.7),0]
            stone(p,[1.17,.82,1.04],'leaf' if i%2 else 'pine')
            for j in range(4):
                q=p+polar(j*1.6)*.72
                solid(q,q-[0,rnd.uniform(1,2.1),0],.115,.012,'leaf',4)
    elif c=='Trees' and style=='Rust County':
        for s in [-1,1]:
            solid([0,0,0],[s*.9,2.97,0],.23,.128,'bark')
            for i in range(4):
                p=polar(i*1.57)*.84+[s,3.76+.18*sin(i),0]
                solid([s*.72,2.45,0],p,.12,.048,'wood')
                stone(p,[1.45,.52,1.28],'mid' if i%2 else 'leaf')
    elif c=='Trees' and style=='Sunny Shores':
        for i in range(3):
            p=polar(i*tau/3)
            solid(p*1.12,[0,1.28,0],.11,.25,'wood')
            q=p+[0,3.8+i*.38,0]
            solid([0,1,0],q,.25,.12,'bark')
            stone(q,[1.65,1.43,1.45],'leaf')
            stone(q+[0,.65,0],[1.23,1.02,1.32],'mid')
            for t in range(5):stone(q+polar(t*1.23)*1.23-[0,.36,0],[.19,.25,.18],'accent',5)
    elif c=='Conifers' and style!='Ember Vale':
        drum(0,5.6,.19,'bark',.063)
        for i in range(7):
            r=1.46-i*.157
            if style=='Deadwood':
                for j in range(6):
                    end=polar(j*tau/6+i)*r+[0,1.12+i*.62,0]
                    solid([0,2.2+i*.62,0],end,r*.31,.016,'pine' if i%2 else 'leaf',5)
            else:drum(1+i*.7,1.87 if style=='Sunny Shores' else 1.21,r,'leaf' if i%2 else 'mid',0,n=8 if style=='Sunny Shores' else 5)
    elif c=='Rocks' and style!='Ember Vale':
        for j in range(3 if alt else 5):
            p=polar(2.4*j)*(.16*j)
            h=(1-j*.16)*(.62 if alt else 1)
            if style=='Deadwood':solid(p,p+[.13,h*1.45,.12],.28,.19,'slate' if j%2 else 'rock',5)
            elif style=='Rust County':
                for i in range(3):stone(p+[0,i*.22*h,0],[.56-i*.09,.24*h,.47-i*.07],'wood' if i==1 else 'rock',6)
            else:
                stone(p,[.47,h*.51,.43],'rock',6)
                if j%2:spike(p+[0,h*.32,0],.072,h*.52,j,'accent')
    elif c=='Grass' and style!='Ember Vale':
        for j in range(13 if alt else 9):
            p=polar(j*2.4)*rnd.uniform(0,.17)
            frond(p,j*2.4,rnd.uniform(.07,.24),.036 if style=='Sunny Shores' else .022,rnd.uniform(.2,.37),'mid' if j%2 else 'leaf')
            if style!='Sunny Shores' and j%4==0:
                q=p+[.04,.35,0];solid(p,q,.009,.006,'leaf',3);solid(q,q+[.015,.082,0],.021,.009,'tip',4)
    else:
        ev.flora(c,alt or 'extruded' in k or k in ('rock_2','rock_4'))
        if c=='Flowers' and k.startswith('flower_') and 'clump' not in k:ev.vertices=ev.vertices[:len(ev.vertices)//5]
        if 'birch' in k:
            for j in range(4):box([.05,.44+j*.37,0],[.43-j*.029,.042,.32-j*.025],'slate',j*2.4)
        if k=='plant_flowers':
            for i in range(4):stone(polar(1.57*i)*.16+[0,.55,.0],[.09,.13,.09],'accent',5)
        if c=='Palms':
            for i in range(5):stone(polar(i*1.26)*.23+[.72,3.96,0],[.19,.25,.19],'wood' if style!='Sunny Shores' else 'accent',5)
        if c=='Dead trees' and style!='Ember Vale':
            for j in range(6):
                p=polar(j*1.05)*.89
                solid(p,[0,.78,0],.045,.22,'bark',5)
                if style=='Deadwood':stone([.19,j*.34+.53,.12],[.18,.076,.16],'shell',6)
    size=rnd.uniform(.83,1.13)*(.65 if 'small' in k else 1.34 if 'bush_large' in k else 1)
    scale=[.7,1.18,.7] if 'birch' in k else [1.13,.89,1.13] if 'maple' in k else [1,1,1]
    a=np.diag(V(scale)*size*V([rnd.uniform(.87,1.1),1,rnd.uniform(.91,1.08)]))
    if c in ('Palms','Dead trees','Conifers','Trees'):a[0,1]=rnd.uniform(-.135,.135)
    normal=np.linalg.inv(a).T
    ev.vertices=[(a@p,ev.unit(normal@n),col) for p,n,col in ev.vertices]

roles={'first_aid_kit':'medkit','first_aid_kit_hard':'medkit','bonfire':'camp','bonfire_fire':'campfire','matchbox':'ammo','radio':'relay','wood_log':'wood','pistol_1':'weapon','battery_big':'battery','battery_small':'battery','water_bottle_1':'water','water_bottle_2':'water','water_bottle_3':'water'}
def equipment(k):
    if k in roles:
        if k.endswith(('small','2','hard')):ev.palette['shell']=ev.palette['pine']
        if k.endswith('3'):ev.palette['shell']=ev.palette['rust']
        prop(roles[k])
    elif k in ('backpack','gas_can'):
        box([0,.44,0],[.68,.82,.39],'pine' if k=='backpack' else 'rust')
        for x in [-.23,.23]:box([x,.45,0],[.08,.88,.42],'ink')
        box([0,.34,.23],[.55,.29,.16],'wood' if k=='backpack' else 'shell')
        box([0,.51,.23],[.56,.075,.19],'bark')
        for x in [-.12,.12]:box([x,.92,0],[.05,.16,.09],'ink')
        box([0,1,0],[.28,.054,.09],'ink')
        if k=='gas_can':drum(.86,.12,.08,'metal',x=.25)
    elif k.startswith(('axe','shovel','raft_paddle','knife')):
        drum(0,.78,.052,'wood',.042);drum(0,.27,.059,'ink');drum(.65,.08,.063,'shell')
        if k.startswith('axe'):
            solid([-.11,.8,0],[.34,.8,0],.11,.19,'slate',4)
            box([.34,.8,0],[.05,.37,.056],'metal')
        elif k=='knife':box([0,.65,0],[.22,.05,.1],'ink');drum(.69,.68,.14,'metal',.015,n=4)
        else:box([0,.95,0],[.29,.43,.075],'slate' if k=='shovel' else 'shell');drum(1.16,.12,.15,'metal',.02,n=4)
    elif k.startswith(('can_','trashcan','propane_tank','bandages')):
        mat={'can_red':'rust','trashcan':'slate','bandages':'glow','propane_tank':'shell'}.get(k,'pine')
        drum(0,.78,.34,mat,.39)
        for h in [.04,.71]:drum(h,.06,.36+.066*h,'metal')
        drum(.35,.12,.368,'wood' if k=='bandages' else 'accent',.376)
        if k in ['can_broken','can_open','bandages']:
            drum(.78,.01,.32 if k!='bandages' else .13,'ink')
            if k=='can_broken':solid([0,.78,-.31],[0,1.19,-.25],.09,.02,'metal',4)
        if k=='trashcan':drum(.78,.11,.44,'ink',.35);box([0,.93,0],[.25,.12,.08],'metal')
        if k=='propane_tank':drum(.78,.19,.38,'shell',.14);drum(.97,.1,.07,'metal');drum(1.07,.04,.16,'rust')
    elif k.startswith('compass'):
        drum(0,.15,.39,'ink');drum(.15,.03,.36,'shell');drum(.18,.02,.31,'glow')
        if k=='compass_open':
            solid([-.22,.21,0],[.26,.21,0],.09,0,'rust',4)
            solid([0,.2,-.33],[0,.6,-.38],.32,.27,'slate',8)
        else:drum(.2,.08,.38,'pine');box([0,.29,0],[.12,.02,.35],'accent')
    elif k.startswith('bear_trap'):
        for i in range(12):
            t=i*tau/12;p=polar(t)*.5
            box(p+[0,.06,0],[.11,.09,.28],'slate',t)
            solid(p+[0,.08,0],p*(.93 if k.endswith('open') else .19)+[0,.25,0],.075,0,'metal',4)
        box([0,.04,0],[1,.074,.1],'ink');drum(.05,.05,.17,'shell')
    elif k.startswith(('pot','pan')):
        h=.49 if 'pot' in k else .17
        drum(0,h,.32,'slate',.42);drum(h,.026,.44,'metal');drum(h+.026,.01,.39,'ink')
        for x in [-1,1] if 'pot' in k else [1]:box([x*(.47 if 'pot' in k else .68),h,0],[.21 if 'pot' in k else .64,.075,.095],'bark')
    elif k.startswith(('torch','match','wooden_torch')):
        drum(0,.8,.059,'ink' if k=='torch' else 'wood');drum(.66,.09,.067,'shell')
        drum(.75,.18,.081,'rust' if k=='match' else 'slate',.14 if 'torch' in k else .069)
        if k.endswith('fire'):spike([0,.93,0],.14,.42,0,'shell')
        elif k=='torch':drum(.93,.04,.13,'glow')
    elif k=='phone':
        box([0,.44,0],[.46,.86,.075],'ink');box([0,.47,.04],[.4,.69,.018],'slate')
        for i in range(3):box([-.13+i*.08,.32+i*.06,.054],[.053,.17+i*.12,.02],'accent')
    elif k=='raft':
        for i in range(-3,4):solid([i*.23,.13,-1],[i*.23,.13,1],.12,.12,'wood' if i%2 else 'bark',7)
        for z in [-.69,.69]:box([0,.25,z],[1.71,.12,.13],'bark')
    elif k=='tent':
        for x in [-1,1]:
            a,b,c,d=[V(p) for p in [[0,1.35,-1.3],[0,1.35,1.3],[x,0,1.3],[x,0,-1.3]]]
            poly([a,b,c,d],'pine',[0,.4,0]);poly([b,c,[0,0,1.3]],'shell',[0,.4,0])
            poly([a,d,[0,0,-1.3]],'pine',[0,.4,0])
            for z in [-1.32,1.32]:solid([0,1.38,z],[x,0,z],.04,.04,'bark')
        poly([[0,1,1.32],[-.6,0,1.32],[.6,0,1.32]],'ink',[0,.4,0])
    elif k.startswith(('pistol','flare_gun','shotgun','revolver')):
        length=1.48 if 'shotgun' in k else .74
        if k.endswith(('off','2')):length*=.76
        box([0,.33,0],[length,.155,.171],'rust' if 'flare' in k else 'slate')
        box([-.31*length,.17,0],[.18,.34,.15],'bark')
        box([.24*length,.43,0],[length*.22,.047,.09],'accent')
        if 'revolver' in k:drum(.2,.23,.145,'ink',x=-.12)
        if 'shotgun' in k:box([-.61*length,.26,0],[.52,.23,.14],'wood')
    else: raise ValueError(k)

def walker(heavy,headgear=None):
    """Rigid skin with limb pivots in metres, facing +Z."""
    nodes=[];pivots=[];weights=[]
    def joint(name,parent,pos):
        weights.extend([len(nodes)-1]*(len(ev.vertices)-len(weights)))
        origin=V(pos)
        if parent is not None:
            nodes[parent].setdefault('children',[]).append(len(nodes))
            origin=origin-pivots[parent]
        nodes.append(dict(name=name,translation=origin.tolist()))
        pivots.append(V(pos))
        return len(nodes)-1
    hip=joint('Hip',None,[0,.86,0])
    box([0,.863,0],[.38,.19,.27],'ink');box([0,.91,.14],[.12,.07,.03],'shell')
    chest=joint('Chest',hip,[0,.945,0])
    coat='pine' if heavy else 'rust'
    solid([0,.94,0],[0,1.379,0],.204,.281,coat,8,pi/8)
    box([0,1.15,.219],[.067,.36,.065],'ink')
    for s in [-1,1]:
        box([s*.143,1.26,.205],[.124,.095,.065],'bark')
        box([s*.143,1.3,.24],[.14,.026,.026],'shell')
    drum(1.37,.12,.155,'bark')
    head=joint('Head',chest,[0,1.45,.04])
    drum(1.47,.294,.158,'bone',.186,z=.08,n=8)
    box([0,1.616,.233],[.294,.096,.071],'ink')
    for s in [-1,1]:box([s*.079,1.622,.274],[.066,.035,.024],'accent')
    box([0,1.504,.233],[.183,.062,.06],'bark')
    for x in [-.05,0,.05]:box([x,1.524,.268],[.027,.023,.014],'bone')
    if heavy:
        drum(1.69,.13,.224,'slate',.159,z=.08);drum(1.689,.036,.237,'ink',z=.096)
        box([0,1.746,.28],[.098,.089,.066],'shell')
    else:
        drum(1.708,.096,.204,'bark',.131,z=.08)
        box([.109,1.73,.218],[.077,.07,.059],'rust')
    if headgear:headgear()
    for s,label in [(-1,'L'),(1,'R')]:
        x=.313*s
        arm=joint('Arm'+label,chest,[x,1.316,0])
        solid([x,1.36,0],[x,1.016,0],.105,.079,coat,7)
        drum(1.239,.068,.107,'shell' if heavy else 'bark',x=x)
        joint('Forearm'+label,arm,[x,1.02,0])
        solid([x,1.047,0],[x,.763,.019],.08,.056,'bone',7)
        drum(.79,.07,.074,'bark',x=x,z=.02)
        box([x,.722,.027],[.115,.144,.123],'bone')
        box([x-s*.063,.753,.06],[.044,.076,.084],'bone')
        x=s*.112
        leg=joint('Thigh'+label,hip,[x,.844,0])
        solid([x,.853,0],[x,.472,0],.113,.092,'slate',7)
        joint('Shin'+label,leg,[x,.476,0])
        solid([x,.489,0],[x,.106,0],.093,.072,'slate',7)
        box([x,.455,.079],[.127,.128,.057],'ink')
        drum(.112,.127,.103,'bark',x=x)
        box([x,.076,.043],[.188,.152,.299],'ink')
    weights.extend([len(nodes)-1]*(len(ev.vertices)-len(weights)))
    binary=base64.b64decode(ev.glb('Walker'))
    offset=20+struct.unpack_from('<I',binary,12)[0]
    doc=json.loads(binary[20:offset]);raw=bytearray(binary[offset+8:])
    def stream(values,kind,ushort=False):
        a=np.array(values,dtype='<u2' if ushort else '<f4')
        views=doc['bufferViews']; acc=doc['accessors']
        views.append(dict(buffer=0,byteOffset=len(raw),byteLength=a.nbytes))
        raw.extend(a.tobytes())
        acc.append(dict(bufferView=len(views)-1,componentType=5123 if ushort else 5126,count=len(a),type=kind))
        if kind=='SCALAR':acc[-1].update(min=[float(a.min())],max=[float(a.max())])
        return len(acc)-1
    attr=doc['meshes'][0]['primitives'][0]['attributes']
    attr['JOINTS_0']=stream([(j,0,0,0) for j in weights],'VEC4',True)
    attr['WEIGHTS_0']=stream([(1,0,0,0)]*len(weights),'VEC4')
    bind=[]
    for p in pivots:
        mat=np.eye(4);mat[3,:3]=-p;bind.append(mat)
    doc['skins']=[dict(joints=list(range(len(nodes))),inverseBindMatrices=stream(bind,'MAT4'),skeleton=0)]
    doc['scenes'][0]['nodes']=[0,len(nodes)]
    nodes.append(dict(name='Ranger',mesh=0,skin=0))
    doc['nodes']=nodes
    doc['animations']=[]
    for action,duration in [('Idle',2.4),('Walk',1.22),('Run',.72),('Attack',.9),('Bite',1.08),('Crawl',1.64)]:
        anim=dict(name='Zombie'+action,samplers=[],channels=[])
        doc['animations'].append(anim)
        times=stream(np.linspace(0,duration,17),'SCALAR')
        def track(j,path,values):
            out=stream(values,'VEC4' if path=='rotation' else 'VEC3')
            anim['channels'].append(dict(sampler=len(anim['samplers']),target=dict(node=j,path=path)))
            anim['samplers'].append(dict(input=times,output=out,interpolation='LINEAR'))
        step={'Walk':.43,'Run':.76,'Crawl':.49}.get(action,0)
        low=action=='Crawl'
        ts=[i*tau/16 for i in range(17)]
        track(hip,'translation',[[.022*sin(t),(.45 if low else .86)+(.011*sin(t) if not step else .038*sin(t)**2),0] for t in ts])
        for j,node in enumerate(nodes[:-1]):
            name=node['name'];side=-1 if name.endswith('L') else 1
            q=[]
            for t in ts:
                swing=sin(t)*side*step
                reach=sin(t*.5)**4 if action in ('Bite','Attack') else 0
                angle=.037*sin(t)
                if name=='Hip':angle=.95 if low else 0
                if name=='Chest':angle=.14+.04*sin(t)+reach*(.54 if action=='Bite' else .27)
                if name=='Head':angle=-.12+.071*cos(t)+.36*reach-(.76 if low else 0)
                if name.startswith('Thigh'):angle=-swing-.12-(.55 if low else 0)
                if name.startswith('Shin'):angle=.2+max(0,side*cos(t))*step*.89+(.53 if low else 0)
                if name.startswith('Arm'):
                    angle=(-1.5 if low else (-.33 if action=='Idle' else -1.02))+.61*swing-.16*side+.055*cos(t)
                    if action=='Attack':angle-=.93*sin(t/2)**2+.38*sin(t)
                if name.startswith('Forearm'):angle=-.42+.111*cos(t)-.11*side+.34*reach
                q.append([sin(angle/2),0,0,cos(angle/2)])
            track(j,'rotation',q)
    doc['buffers'][0]['byteLength']=len(raw)
    doc['asset']['generator']='HANNES Game / Ember Vale'
    header=json.dumps(doc,separators=(',',':')).encode()
    header+=b' '*(-len(header)%4)
    content=struct.pack('<I4s',len(header),b'JSON')+header+struct.pack('<I4s',len(raw),b'BIN\0')+raw
    return struct.pack('<4sII',b'glTF',2,len(content)+12)+content

def catalog():
    path=root/'catalog.json'
    data=json.loads(path.read_text())
    for row in data['assets']:
        k=row['id'].split('.')[1];start(k,'Ember Vale')
        if row['role']=='actor':
            heavy=k.endswith('smooth')
            model=walker(heavy)
            raw=root/'runtime'/('Ranger.bin' if heavy else 'Wanderer.bin')
            raw.parent.mkdir(exist_ok=True)
            raw.write_bytes(model)
            row['name']='Lost Ranger' if heavy else 'Wanderer'
            points=np.array([p for p,n,c in ev.vertices])
            row['idle_bounds']=np.r_[points.min(0),np.ptp(points,axis=0)].round(6).tolist()
            row['triangles']=len(points)//3
        else:
            if row['pack']=='nature':grow(k,row['category'])
            else:equipment(k)
            model=base64.b64decode(ev.glb(k))
        target=root.parent/row['scene'].removeprefix('res://')
        target.parent.mkdir(exist_ok=True,parents=True)
        target.write_bytes(model)
    path.write_text(json.dumps(data,indent=2)+'\n')
    print(len(data['assets']),'Ember Vale models built')
    return data['assets']

def themed_object(slot):
    """Timber chests and lanterns, steel lockers and sirens, marine cases and floats."""
    dark=style=='Deadwood'
    yard=style=='Rust County'
    if slot in ('relay','survey_marker'):
        if dark:
            for x in [-.22,.22]:drum(0,1.52,.066,'wood',x=x,n=5)
            for y in [.16,1.39]:box([0,y,0],[.69,.13,.17],'bark')
            drum(.27,.12,.31,'ink');drum(.39,.66,.23,'glow',.21,n=6)
            for i in range(6):
                p=polar(i*tau/6)*.23
                solid(p+[0,.37,0],p+[0,1.07,0],.024,.019,'slate',4)
            drum(1.05,.26,.38,'ink',.11,n=6)
            if slot=='relay':
                for i in [-1,1]:solid([0,1.46,0],[i*.48,2,0],.031,.02,'metal')
            else:box([.28,.99,.14],[.56,.16,.08],'accent')
        elif yard:
            drum(0,.19,.53,'slate');drum(.19,1.12,.18,'shell')
            for i in range(3):drum(.25+i*.28,.14,.192,'accent')
            box([0,.88,.18],[.64,.58,.34],'shell')
            for i in range(4):box([0,.73+i*.089,.363],[.49,.045,.04],'ink')
            drum(1.3,.12,.36,'ink')
            if slot=='relay':
                for x in [-1,1]:
                    solid([0,1.59,0],[.51*x,1.62,0],.084,.34,'metal',8)
                    solid([.51*x,1.62,0],[.52*x,1.62,0],.29,.29,'ink',8)
            else:drum(1.42,.39,.243,'glow',.184);drum(1.81,.06,.22,'ink')
        else:
            drum(0,.22,.38,'ink',.58);drum(.22,.37,.58,'accent',.34)
            drum(.36,.09,.503,'glow',.442);drum(.59,.87,.101,'metal')
            for i in range(3):
                p=polar(i*tau/3)*.31
                solid(p+[0,.55,0],[0,1.39,0],.026,.028,'ink')
            drum(1.36,.1,.24,'ink');drum(1.46,.21,.176,'glow');drum(1.67,.07,.19,'shell')
            if slot=='relay':drum(1.74,.64,.027,'slate');drum(2.38,.074,.061,'accent')
            else:poly([[0,1.3,0],[.62,1.19,0],[0,1,0]],'accent',[0,0,-1])
        return
    prop(slot)
    if slot in ('crate','ammo','medkit','food'):
        if dark:
            for j in range(5):box([(j-2)*.24,.899,0],[.217,.06,.85],'wood' if j%2 else 'bark')
            for z in [-.49,.49]:
                for x in [-.58,.58]:box([x,.44,z],[.09,.77,.072],'wood')
        elif yard:
            for j in range(7):
                box([(j-3)*.15,.89,0],[.068,.046,.73],'metal')
            for z in [-.5,.5]:
                for x in [-.48,.48]:
                    for y in [.21,.66]:solid([x,y,z*.95],[x,y,z*1.1],.047,.047,'accent',6)
        else:
            for x in [-.7,.7]:
                box([x,.49,0],[.063,.17,.45],'glow')
                for z in [-.36,.36]:box([x,.42,z],[.061,.71,.089],'shell')
        if slot=='crate':
            for z in [-.5,.5]:
                box([0,.77,z],[.21,.26,.063],'metal')
                box([0,.73,z*1.09],[.104,.097,.043],'ink')
            for x in [-.72,.72]:
                for z in [-.15,.15]:box([x,.52,z],[.153,.086,.083],'slate')
                box([x*1.09,.52,0],[.063,.086,.38],'bark' if dark else 'accent')
    elif slot in ('battery','water'):
        for i in range(4 if yard else 2):drum(.25+i*.119,.044,.338,'metal' if yard else 'wood' if dark else 'glow')
        if slot=='water':
            for h in [.35,.76]:box([.387,h,0],[.26,.069,.083],'ink')
            box([.5,.56,0],[.072,.47,.088],'ink')
    elif slot=='weapon':
        box([.24,.21,0],[.27,.09,.13],'wood' if dark else 'accent')
        if yard:box([0,.47,0],[.19,.12,.11],'slate')
    elif slot=='wood':
        for x in [-.28,.28]:solid([x-.03,.22,0],[x+.03,.22,0],.31,.31,'ink' if yard else 'tip',8)
    elif slot in ('camp','campfire'):
        if yard:
            for i in range(12):box(polar(i*tau/12)*.76+[0,.24,0],[.078,.46,.39],'slate' if i%2 else 'shell',i*tau/12)
        elif dark:
            for i in range(3):solid(polar(i*tau/3)*.85,[0,1.58,0],.057,.04,'bark')
        else:
            for i in range(4):stone(polar(i*1.57)*.86,[.23,.14,.17],'glow',6)

def make_pack(theme,rows):
    data=json.loads((ev.ROOT/'Ember-Vale.hannespack').read_text())
    data.update(name=theme,id=theme.lower().replace(' ','-'),style={'Deadwood':'Haunted forest / hanging moss, pitch, lantern light','Rust County':'Salvage yard / oxides, ochre, safety stripes','Sunny Shores':'Island station / palm green, marine blue, coral'}[theme])
    labels={
    'Deadwood':'Weeping alder|Hollow fir|Shelf fungus snag|Dusk palm|Fen sedge|Reed tuft|Grave basalt|Split basalt|Briar|Night bloom|Marsh fan|Ghost flower|Ironbound chest|Lantern cell|Ranger rounds|Trail rations|Flask|Medic satchel|Watch pistol|Kindling|Tripod|Lit tripod|Watch lantern|Waylight',
    'Rust County':'Mesa acacia|Scrub pine|Scorched snag|Dust palm|Wild oats|Straw clump|Red mesa|Shale|Chaparral|Copper bloom|Yucca|Gold star|Riveted locker|Dynamo cell|Shell case|Lunch tin|Field bottle|Rescue box|Yard sidearm|Bound logs|Steel brazier|Lit brazier|Siren tower|Hazard post',
    'Sunny Shores':'Mango tree|Island pine|Driftwood tree|Coconut palm|Dune grass|Beach tuft|Sandstone|Reef stones|Lagoon hedge|Hibiscus|Beach fan|Sunburst|Marine case|Buoy cell|Dry tin|Picnic box|Water flask|Lifeguard kit|Patrol pistol|Palm logs|Shell fire pit|Beach bonfire|Radio buoy|Flag buoy'
    }[theme].split('|')
    slot_by_ref={ref:slot for slot,ref in data['roles'].items()}
    assert len(labels)==len(data['models'])==24
    for m,label in zip(data['models'],labels):
        k=m['id'];start(k,theme);m['name']=label
        if m['category']=='Props':
            slot=slot_by_ref.get('local:'+k,'crate')
            themed_object(slot)
        else:
            grow(k,m['category'],k.endswith('cluster'))
        m['glb']=ev.glb(k)
    # Catalog vegetation placed on neutral anchors follows the same theme.
    for i,r in enumerate(rows):
        if r['pack']=='nature':
            options=data['vegetation'][r['category']]
            data['replacements'][r['id']]=options[i%len(options)]
    target=ev.ROOT/(theme.replace(' ','-')+'.hannespack')
    target.write_text(json.dumps(data,separators=(',',':')))
    print(theme,len(data['models']),target.stat().st_size)

if __name__=='__main__':
    rows=catalog()
    for name in list(styles)[1:]:make_pack(name,rows)
