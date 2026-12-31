extends RefCounted
## Self-contained station kit. Materials are shared across the expedition.
const INK:=Color("#142334")
const ALLOY:=Color("#53647b")
const IVORY:=Color("#dce7e5")
const AMBER:=Color("#ffb43b")
const CYAN:=Color("#43f3e5")
const RED:=Color("#ff514f")
var palette:Dictionary={}

func material(color:Color,lit:=false)->StandardMaterial3D:
	var key:=color.to_html()+str(lit)
	if palette.has(key): return palette[key]
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=.55
	if lit: m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	palette[key]=m
	return m

func part(parent:Node3D,mesh:Mesh,at:Vector3,color:Color,lit:=false)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=mesh
	n.position=at
	n.material_override=material(color,lit)
	if lit: n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

func box(p:Node3D,at:Vector3,size:Vector3,c:Color,lit:=false)->MeshInstance3D:
	var m:=BoxMesh.new()
	m.size=size
	return part(p,m,at,c,lit)

func collar(p:Node3D,y:float,r:float,h:float,c:Color,lit:=false)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.radial_segments=8
	mesh.top_radius=r
	mesh.bottom_radius=r*1.08
	mesh.height=h
	return part(p,mesh,Vector3.UP*y,c,lit)

func ring(p:Node3D,r:float,c:Color)->MeshInstance3D:
	var mesh:=TorusMesh.new()
	mesh.inner_radius=r*.93
	mesh.outer_radius=r
	mesh.rings=8
	mesh.ring_segments=32
	return part(p,mesh,Vector3.ZERO,c,true)

func caption(p:Node3D,y:float,c:Color)->Label3D:
	var label:=Label3D.new()
	label.position.y=y
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.005
	label.font_size=38
	label.outline_size=10
	label.modulate=c
	p.add_child(label)
	return label

func node(p:Node3D,at:Vector3)->Node3D:
	var n:=Node3D.new()
	p.add_child(n)
	n.position=at
	return n

func station(p:Node3D,at:Vector3,custom:ArrayMesh)->Dictionary:
	var root:=node(p,at)
	collar(root,.03,.87,.32,INK)
	var light:=collar(root,.23,.78,.10,AMBER,true)
	collar(root,.32,.82,.10,ALLOY)
	if custom!=null:
		var obj:=MeshInstance3D.new()
		obj.mesh=custom
		var b:=custom.get_aabb()
		var s:=2.2/maxf(.001,b.size[b.size.max_axis_index()])
		obj.scale=Vector3.ONE*s
		obj.position=Vector3.UP*.37-Vector3(b.get_center().x,b.position.y,b.get_center().z)*s
		root.add_child(obj)
	else:
		collar(root,.68,.44,.68,IVORY)
		collar(root,1.39,.22,1.12,INK)
		collar(root,1.78,.26,.56,CYAN,true)
		collar(root,2.1,.32,.12,ALLOY)
		for side in [-1,1]:
			box(root,Vector3(.4*side,1.45,0),Vector3(.12,1.48,.21),IVORY)
			box(root,Vector3(.4*side,2.24,0),Vector3(.12,.1,.21),AMBER,true)
	for side in [-1,1]:
		var fin:=box(root,Vector3(.84*side,.93,0),Vector3(.28,1.50,.43),ALLOY)
		fin.rotation.z=side*-.21
		box(root,Vector3(1.0*side,1.72,0),Vector3(.25,.095,.4),IVORY)
	var halo:=ring(root,.44,CYAN)
	halo.position.y=2.65
	return {"node":root,"lamp":light,"halo":halo,"online":false,"label":caption(root,3.06,CYAN)}

# Two rosettes sprout from the rim. One shared mesh per deposit, including
# the luminous tips, keeps draw calls independent of the leaf count.
var fronds:ArrayMesh
func flora()->ArrayMesh:
	if fronds!=null: return fronds
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1,1]:
		var origin:=Vector3(.51*side,.10,.08*side)
		for j in 9:
			var angle:=j*2.4
			var out:=Vector3(cos(angle),0,sin(angle))
			var span:=out.cross(Vector3.UP)*.073
			var mid:=origin+out*(.29+.065*(j%3))+Vector3.UP*(.20+.13*(j%4))
			var end:=mid+out*.32+Vector3.UP*(.03+.04*(j%3))
			var spine:=mid+Vector3.UP*.075
			var verts:=[origin,mid-span,spine,mid+span,mid.lerp(end,.78),end]
			for k in [0,1,2,0,2,3,1,4,2,3,2,4,1,5,4,3,4,5]:
				st.set_color([Color("#241637"),Color("#47307b"),Color("#347593"),Color("#096672"),Color("#2bbbad"),CYAN][k])
				st.add_vertex(verts[k])
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	st.set_material(mat)
	fronds=st.commit()
	return fronds

func vein(p:Node3D,at:Vector3)->Dictionary:
	var root:=node(p,at)
	collar(root,.02,.66,.29,INK)
	var plant:=MeshInstance3D.new()
	plant.mesh=flora()
	plant.rotation.y=at.x+at.z
	root.add_child(plant)
	var ore:=node(root,Vector3.UP*.15)
	for i in 5:
		var blade:=node(ore,Vector3.ZERO)
		blade.rotation.y=i*TAU/4.0
		var tip:=node(blade,Vector3.ZERO)
		tip.rotation.z=0 if i==0 else .6
		var height:=1.09 if i==0 else .55+.12*(i%3)
		var bar:=collar(tip,height*.5,.21,height,Color("#ff941f"))
		bar.mesh.radial_segments=5
		var spike:=collar(tip,height+.175,.2,.35,Color("#ffe584"),true)
		spike.mesh.radial_segments=5
		spike.mesh.top_radius=0
	var rim:=ring(root,.76,AMBER)
	rim.position.y=.17
	return {"node":root,"ore":ore,"rim":rim,"regen":0.0,"label":caption(root,1.95,AMBER)}

func drone(p:Node3D,at:Vector3)->Dictionary:
	var root:=node(p,at)
	var body:=node(root,Vector3.ZERO)
	box(body,Vector3.ZERO,Vector3(.68,.35,.72),INK)
	box(body,Vector3.UP*.16,Vector3(.57,.13,.61),IVORY)
	var lens:=box(body,Vector3(0,0,-.38),Vector3(.43,.11,.08),RED,true)
	for side in [-1,1]:
		var wing:=node(body,Vector3(.61*side,.06,0))
		wing.rotation.z=side*-.14
		box(wing,Vector3(-.25*side,0,0),Vector3(.32,.11,.25),ALLOY)
		var rotor:=ring(wing,.31,IVORY)
		rotor.scale.y=3
		collar(wing,0,.115,.17,INK)
		collar(wing,-.11,.08,.05,RED,true)
		box(wing,Vector3(0,0,.34),Vector3(.11,.18,.23),ALLOY)
	var ray:=box(p,Vector3.ZERO,Vector3.ONE,RED,true)
	ray.hide()
	return {"node":root,"body":body,"lens":lens,"ray":ray,"label":caption(root,.65,RED)}

# A single strip follows the terrain at the pickup perimeter. Sample once,
# after the world is in the physics tree, even if the player restarts.
func pickup_band(parent:Node3D,player:CharacterBody3D,radius:float)->MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var space:=parent.get_world_3d().direct_space_state
	var previous:=Vector3.ZERO
	for i in 65:
		var angle:=TAU*(i%64)/64.0
		var point:=Vector3(cos(angle),0,sin(angle))*radius
		var p:=parent.to_global(point)
		var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*2.6,p-Vector3.UP*3.0)
		ray.exclude=[player.get_rid()]
		var hit:=space.intersect_ray(ray)
		if not hit.is_empty(): point.y=hit.position.y-p.y
		var rise:=Vector3.UP*.15
		point.y+=.045
		if i>0 and i%8!=0 and absf(previous.y-point.y)<.9:
			for vertex in [previous,point,point+rise,previous,point+rise,previous+rise]:
				st.add_vertex(vertex)
		previous=point
	var band:=MeshInstance3D.new()
	band.mesh=st.commit()
	var mat:=material(CYAN,true).duplicate() as StandardMaterial3D
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	band.material_override=mat
	band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(band)
	return band

# Short-range orbital tender. Both engines have independent exhaust plumes.
func shuttle(p:Node3D,at:Vector3,player:CharacterBody3D,radius:float)->Dictionary:
	var root:=node(p,at)
	root.name="ShuttlePickup"
	pickup_band(root,player,radius)
	var beacon:=node(root,Vector3.ZERO)
	collar(beacon,.13,.43,.33,INK)
	collar(beacon,.32,.39,.09,CYAN,true)
	var wave:=ring(beacon,.58,CYAN)
	var tag:=caption(root,2.1,CYAN)
	tag.pixel_size=.007
	var craft:=node(root,Vector3.ZERO)
	var orange:=Color("#f57329")
	box(craft,Vector3.ZERO,Vector3(1.86,1.05,3.54),IVORY)
	box(craft,Vector3(0,-.55,.18),Vector3(1.61,.29,3.18),INK)
	box(craft,Vector3(0,.61,.39),Vector3(1.39,.31,2.30),ALLOY)
	box(craft,Vector3(0,.1,-1.89),Vector3(1.68,.74,.96),INK).rotation.x=.32
	box(craft,Vector3(0,.10,-2.36),Vector3(1.33,.15,.06),CYAN,true).rotation.x=.32
	box(craft,Vector3(0,-.42,-1.84),Vector3(1.74,.34,1.31),orange).rotation.x=.08
	box(craft,Vector3(0,-.71,0),Vector3(.84,.05,1.39),CYAN,true)
	var jets:Array[MeshInstance3D]=[]
	for side in [-1,1]:
		var arm:=node(craft,Vector3(1.64*side,.02,.22))
		arm.rotation.z=side*.16
		box(arm,Vector3.ZERO,Vector3(1.86,.34,1.56),ALLOY)
		box(arm,Vector3(0,0,-.78),Vector3(1.78,.21,.08),orange)
		var pod:=node(arm,Vector3(.77*side,0,0))
		pod.rotation.z=-side*.16
		box(pod,Vector3.ZERO,Vector3(.94,.95,2.49),orange)
		box(pod,Vector3(0,.46,.12),Vector3(.91,.18,1.29),IVORY)
		box(pod,Vector3(0,0,-1.25),Vector3(.83,.71,.12),INK)
		box(pod,Vector3(0,0,-1.33),Vector3(.56,.13,.04),IVORY,true)
		box(pod,Vector3(.48*side,0,0),Vector3(.05,.12,1.92),CYAN,true)
		var tail:=box(craft,Vector3(.81*side,.78,1.49),Vector3(.19,1.25,1.14),orange)
		tail.rotation.x=.45
		tail.rotation.z=-.23*side
		for z in [-.63,.63]:
			var nozzle:=node(pod,Vector3(0,-.5,z))
			collar(nozzle,-.08,.44,.28,INK)
			collar(nozzle,-.27,.39,.12,CYAN,true)
			var jet:=collar(nozzle,-.57,.28,.59,Color("#91faff"),true)
			jet.mesh.bottom_radius=.06
			jets.append(jet)
	return {"node":root,"ship":craft,"wave":wave,"tag":tag,"jets":jets}
