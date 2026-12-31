"""Generate HANNES v3 themes from our original catalog and pack templates."""
from pathlib import Path
import base64, json, struct, subprocess, sys
import build_collection as b
from build_collection import ev,start,box,solid,polar,stone,spike,drum,V,color,pi,tau
import numpy as np
from random import Random

ROOT=ev.ROOT
FROST='142239 354461 97b7c8 346782 f29a62 91fbec 3e4159 787797 2a5363 327487 5aaeac 85d3bc 525b74'
SIGNAL='171833 343956 8f9ec4 563baa f8bd45 62eeef 352945 655172 274653 358486 6bc5bb e6b943 4c4863'
def add_detail(k,name):
    # Equipment families use the same metre-scale silhouette. The trim
    # follows the housing, rather than a generic overlay at the mesh pivot.
    if name=='Ember Vale':return
    if k=='tent':
        if name in ('Sunny Shores','Deadwood'):
            for x in [-1,1]:
                solid([x*.81,0,1.66],[0,1.28,1.3],.043,.038,'wood')
            for j in range(7):
                x=(j-3)*.2
                box([x,1.275-abs(x)*1.17,1.37],[.19,.095,.23],'accent' if j%2 else 'glow')
        else:
            for z in [-1.23,0,1.23]:
                for s in [-1,1]:solid([0,1.37,z],[s*1.03,0,z],.085,.085,'metal',6)
            box([0,1.34,.0],[.23,.16,2.73],'shell')
            box([0,1.4,1.36],[.16,.11,.08],'glow')
    elif k=='raft':
        for s in [-1,1]:
            if name in ('Rust County','Frost Relay','Signal Ridge'):
                solid([s*.82,.17,-1],[s*.82,.17,1],.17,.17,'shell',8)
                for z in [-.8,.8]:solid([s*.82,.17,z-.05],[s*.82,.17,z+.05],.18,.18,'accent',8)
            else:
                solid([s*.68,.33,-.74],[s*.68,.33,.74],.073,.073,'wood')
        if name=='Sunny Shores':
            drum(.24,1.49,.044,'wood')
            ev.poly([[0,1.69,0],[.68,.54,0],[0,.54,0]],'glow',[0,0,-1])
    elif k=='backpack':
        solid([-.45,.79,.19],[.45,.79,.19],.125,.125,'wood' if name=='Deadwood' else 'shell',8)
        for x in [-.23,.23]:solid([x-.038,.79,.19],[x+.038,.79,.19],.137,.137,'ink',8)
        for x in [-.34,.34]:drum(.17,.43,.09,'accent',x=x)
    elif k in ('phone','gas_can'):
        z=.068 if k=='phone' else .225
        box([0,.676,z],[.26,.055,.022],'glow')
    elif k.startswith(('pan','pot','can_','trashcan','propane_tank','bandages')):
        drum(.082,.036,.375,'accent')
    elif k.startswith(('axe','shovel','raft_paddle','knife','torch','wooden_torch')):
        for i in range(3):drum(.058+i*.064,.029,.065,'accent')
    elif k.startswith(('pistol','shotgun','revolver','flare_gun')):
        for z in [-.101,.101]:box([0,.34,z],[.195,.049,.041],'shell')
    elif k.startswith('water_bottle'):
        for i in range(2):drum(.26+i*.34,.068,.34,'accent')

def dress(name):
    # Additional head geometry bound to the Head joint before the arm joints.
    if name=='Deadwood':
        for s in [-1,1]:
            a=V([.135*s,1.74,.06]);q=a+[s*.166,.184,-.04]
            solid(a,q,.044,.027,'wood',5);solid(q,q+[.026*s,.157,-.04],.029,0,'bone',5)
            solid(q,q+[.135*s,.096,.03],.019,0,'bone',5)
    elif name=='Rust County':
        for s in [-1,1]:solid([.084*s,1.497,.24],[.084*s,1.497,.315],.059,.063,'shell',8)
        box([0,1.519,.28],[.09,.138,.047],'slate')
        box([0,1.694,.252],[.43,.026,.186],'accent')
    elif name=='Sunny Shores':
        drum(1.71,.045,.325,'tip',.282,z=.08,n=12)
        drum(1.746,.085,.198,'wood',.163,z=.08)
        drum(1.748,.035,.205,'accent',z=.08)
    elif name=='Frost Relay':
        for s in [-1,1]:
            box([s*.186,1.615,.065],[.081,.19,.175],'shell')
            box([s*.186,1.625,.16],[.044,.086,.029],'glow')
        box([0,1.622,.268],[.287,.048,.045],'glow')
    elif name=='Signal Ridge':
        for s in [-1,1]:
            solid([.18*s,1.65,.06],[.24*s,1.941,.07],.058,.012,'shell',5)
            box([s*.205,1.79,.084],[.034,.095,.034],'glow')
        box([0,1.535,.269],[.056,.116,.032],'metal')

def full(name,rows,seed,signal):
    is_ridge=name=='Signal Ridge'
    p=seed
    code=name.lower().replace(' ','-')
    p.update(version=3,name=name,id=code,design=code,notice='Original HANNES Game artwork.\n'+(b.root.parent/'LICENSE').read_text())
    if is_ridge:
        p['style']='Survey field / indigo, golden crystal and cyan'
        p['notice']+='\n'+signal['notice']
        # Retain all three original public IDs, including the collectible spire.
        for old,ref in [('cargo','supply-chest'),('uplink','transmitter'),('prism','snag')]:
            idx=next(i for i,m in enumerate(p['models']) if m['id']==ref)
            p['models'][idx]=next(m for m in signal['models'] if m['id']==old)
        p['roles']['relay']='local:uplink'
        p['vegetation']['Dead trees']=['local:prism']
        for m in p['models']:
            if m['id'] in ['cargo','uplink','prism']:continue
            start(m['id'],name);ev.ice=True
            if m['category']=='Props':
                ev.prop(next(key for key,val in p['roles'].items() if val=='local:'+m['id']))
            else:ev.flora(m['category'],m['id'].endswith('cluster'))
            m['name']='Ridge '+m['name'];m['glb']=ev.glb(m['id'])
    anchors={k:v for k,v in p['replacements'].items() if k.startswith('survival.')}
    if is_ridge:anchors['survival.radio']='local:uplink'
    anchors['crate']='local:cargo' if is_ridge else 'local:supply-chest'
    pools=p['vegetation']
    remaining={k:list(v) for k,v in pools.items()}
    for r in rows:
        if r['role']=='actor':continue
        key=r['id'];k=key.split('.')[1];cat=r['category'] if r['pack']=='nature' else 'Props'
        if key in anchors:continue
        if cat!='Props' and remaining[cat]:
            anchors[key]=remaining[cat].pop(0);continue
        model='ev-'+k.replace('_','-')
        start(k,name)
        if cat=='Props':
            b.equipment(k);add_detail(k,name)
        elif is_ridge and cat=='Dead trees':
            for j in range(5):
                spike(polar(j*2.39)*j*.23,.49-j*.066,4.7-j*.79,j,'accent' if j%2 else 'mid')
        elif name in ['Frost Relay','Signal Ridge']:
            ev.ice=True
            ev.flora(cat,('extruded' in k or k.endswith(('2','4'))))
            if k.startswith('petals'):ev.vertices=ev.vertices[:len(ev.vertices)//5]
            if cat=='Dead trees':
                for i in range(3):spike(polar(i*tau/3)*.46,.162,.879+i*.17,i,'mid')
            rng=ev.rng
            scale=V([rng.uniform(.76,1.19),rng.uniform(.82,1.08),rng.uniform(.8,1.14)])
            if cat=='Trees' and 'maple' in k:scale*=V([1.13,.77,1.14])
            ev.vertices=[(v*scale,ev.unit(n/scale),c) for v,n,c in ev.vertices]
        else:
            b.grow(k,cat)
        size=r['target_size_m']
        if not size:size=float(max(np.ptp([v for v,n,col in ev.vertices],axis=0)))
        p['models'].append(dict(id=model,name=r['name'],category=cat,size_m=max(.05,round(size,4)),size_axis=r['size_axis'],collision=r['collision_hint'],glb=ev.glb(model)))
        anchors[key]='local:'+model
        if cat!='Props':pools[cat].append('local:'+model)
    p['replacements']=anchors
    assert len(anchors)==len(set(anchors.values()))==len(p['models'])==117
    assert all(len(v)<=16 for v in pools.values())
    assert all(m['collision'] in ('static','none','trunk') for m in p['models'])
    raw=json.dumps(p,separators=(',',':')).encode()
    assert len(raw)<12*1024**2 and sum(len(base64.b64decode(m['glb'])) for m in p['models'])<8*1024**2
    path=ROOT/(name.replace(' ','-')+'.hannespack')
    path.write_bytes(raw)
    print(name,len(raw),flush=True)
    if name!='Ember Vale':
        for heavy,label in [(True,'Ranger'),(False,'Wanderer')]:
            start(label,name);ev.palette['rust']=ev.palette['shell']
            actor=b.walker(heavy,lambda:dress(name))
            (b.root/'runtime'/(code+'-'+label+'.bin')).write_bytes(actor)
if __name__=='__main__':
    # The Signal Ridge seed keeps the three CC0 originals verbatim.
    path=Path(__file__).with_name('signal-ridge-seed.json')
    signal=json.loads(path.read_text())
    for script in ('build_theme_examples.py','build_collection.py'):
        subprocess.run([sys.executable,str(Path(__file__).with_name(script))],check=True)
    rows=json.loads((b.root/'catalog.json').read_text())['assets']
    b.styles.update({'Frost Relay':FROST,'Signal Ridge':SIGNAL})
    seeds={name:json.loads((ROOT/(name.replace(' ','-')+'.hannespack')).read_text()) for name in b.styles if name!='Signal Ridge'}
    seeds['Signal Ridge']=json.loads(json.dumps(seeds['Frost Relay']))
    for name,p in seeds.items():full(name,rows,p,signal)
