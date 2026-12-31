extends RefCounted
## Portable devices are built from the resolved mission, never from editor nodes.
var steel:=Color("#415364")
var ink:=Color("#16222d")
var alloy:=Color("#99a6aa")
var paint:=Color("#e7a339")
const RED:=Color("#ff644f")
const GREEN:=Color("#6af8c0")
const REACH:=2.5
const OPEN_TIME:=1.15
var design:="ember-vale"
var glow:=Color("#ffcf82")
var mode:Node3D
var items:Dictionary={}
var materials:Dictionary={}
var prompt:Label
var focus:=-1
var pending:=-1
var consumed:=false

func box(parent:Node3D,pos:Vector3,size:Vector3,color:Color,lit:=false)->MeshInstance3D:
	var piece:=MeshInstance3D.new()
	var shape:=BoxMesh.new()
	shape.size=size
	piece.mesh=shape
	piece.position=pos
	piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if lit else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var key:=color.to_html()+str(lit)
	if not materials.has(key):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=color
		mat.roughness=.68
		if lit: mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		materials[key]=mat
	piece.material_override=materials[key]
	parent.add_child(piece)
	return piece

func solid(parent:Node3D,at:Vector3,size:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	var collider:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size
	collider.shape=shape
	body.position=at
	body.add_child(collider)
	parent.add_child(body)
	return body

func mark(parent:Node3D,height:float,text:String)->Label3D:
	var label:=Label3D.new()
	label.text=text
	label.font_size=42
	label.outline_size=10
	label.pixel_size=.004
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y=height
	label.modulate=Color("#ffdb84")
	label.visibility_range_end=22
	parent.add_child(label)
	return label

func build_source(item:Dictionary)->void:
	var p:Node3D=item.source
	var generator:bool=item.rule.trigger=="generator"
	var half:=.61 if generator else .25
	var deep:=.39 if generator else .16
	var y:=.86 if generator else 1.15
	box(p,Vector3(0,.01,0),Vector3(2*half+.15,.52,2*deep+.12),ink)
	if generator:
		box(p,Vector3(0,.64,0),Vector3(1.22,.81,.76),paint)
		box(p,Vector3(0,1.08,0),Vector3(1.28,.10,.82),steel)
		for x in [-.55,.55]:
			box(p,Vector3(x,.66,0),Vector3(.09,.86,.82),ink)
		for z in [-.39,.39]:
			box(p,Vector3(-.25,.65,z),Vector3(.40,.49,.035),ink)
			for i in 5: box(p,Vector3(-.25,.48+i*.082,z*1.05),Vector3(.33,.028,.04),steel)
		box(p,Vector3(-.42,1.23,-.16),Vector3(.12,.32,.12),steel)
		box(p,Vector3(-.42,1.41,-.16),Vector3(.17,.05,.17),ink)
		box(p,Vector3(.25,1.15,.06),Vector3(.21,.055,.21),alloy)
	else:
		box(p,Vector3(0,.62,0),Vector3(.16,.88,.16),steel)
		box(p,Vector3(0,1.15,0),Vector3(.54,.65,.32),paint)
		box(p,Vector3(0,1.51,0),Vector3(.6,.09,.38),ink)
		box(p,Vector3(0,1.14,-.17),Vector3(.38,.47,.04),steel)
	if design in ["ember-vale","deadwood"]:
		for side in [-1,1]:
			box(p,Vector3(side*half,y-.14,0),Vector3(.059,.76,deep*2+.05),alloy)
	elif design=="sunny-shores":
		for j in 3:
			box(p,Vector3((j-1)*half*.65,1.15 if generator else 1.57,0),Vector3(half*.56,.045,deep*2),alloy if j%2==0 else paint)
	elif generator:
		for j in 4:
			box(p,Vector3(-.25+j*.135,1.16,-.19),Vector3(.062,.13,.28),alloy)
	else:
		box(p,Vector3(0,1.57,0),Vector3(.4,.055,.24),alloy)
	item.body=solid(p,Vector3(0,.61,0),Vector3(half*2,1.42 if generator else 1.85,deep*2))
	var x:=.245 if generator else 0.0
	box(p,Vector3(x,y-.05,deep+.014),Vector3(.39,.46,.05),ink)
	item.lever=Node3D.new()
	item.lever.position=Vector3(x,y-.10,deep+.05)
	p.add_child(item.lever)
	box(item.lever,Vector3(0,0,.09),Vector3(.055,.058,.2),alloy)
	box(item.lever,Vector3(0,0,.2),Vector3(.22,.075,.08),paint)
	item.off=box(p,Vector3(x,y+.10,deep+.045),Vector3(.24,.045,.02),RED,true)
	item.on=box(p,Vector3(x,y+.10,deep+.045),Vector3(.24,.045,.02),GREEN,true)

func build_gate(item:Dictionary)->void:
	var p:Node3D=item.target
	for x in [-1.66,1.66]:
		box(p,Vector3(x,1.53,0),Vector3(.36,3.8,.56),steel)
		box(p,Vector3(x,.16,0),Vector3(.54,1.05,.74),ink)
		box(p,Vector3(x,1.36,0),Vector3(.39,.28,.59),paint)
		solid(p,Vector3(x,1.5,0),Vector3(.44,3.8,.65))
	box(p,Vector3(0,3.20,0),Vector3(3.96,.55,.72),ink)
	box(p,Vector3(0,3.36,0),Vector3(3.82,.095,.75),paint)
	if design in ["deadwood","ember-vale","sunny-shores"]:
		for s in [-1.0,1.0]:
			var eave:=box(p,Vector3(.96*s,3.62,0),Vector3(2.07,.145,.78),steel)
			eave.rotation.z=-s*.18
	else:
		for x in [-1.65,1.65]:
			box(p,Vector3(x,3.57,0),Vector3(.41,.19,.41),alloy)
	item.locked=box(p,Vector3(0,3.14,0),Vector3(1.25,.11,.76),RED,true)
	item.unlocked=box(p,Vector3(0,3.14,0),Vector3(1.25,.11,.76),GREEN,true)
	item.door=solid(p,Vector3(0,1.3,0),Vector3(3.04,3.36,.27))
	item.door.name="ClosedGate"
	item.panels=[]
	for i in 6:
		var panel:=box(p,Vector3.ZERO,Vector3(3.03,.567,.20),steel if i%2==0 else steel.lightened(.13))
		box(panel,Vector3(0,-.224,0),Vector3(3,.054,.23),ink)
		if i==2 or i==5:
			for n in 9:
				var stripe:=box(panel,Vector3(-1.28+n*.32,0,0),Vector3(.15,.34,.235),paint)
				stripe.rotation.z=-.42
		item.panels.append(panel)

func build_lamp(item:Dictionary)->void:
	var p:Node3D=item.target
	box(p,Vector3(0,.12,0),Vector3(.48,.88,.48),ink)
	box(p,Vector3(0,1.77,0),Vector3(.15,2.7,.15),steel)
	box(p,Vector3(0,.7,0),Vector3(.17,.16,.17),paint)
	box(p,Vector3(0,3.2,0),Vector3(.85,.15,.85),ink)
	solid(p,Vector3(0,1.48,0),Vector3(.27,3.4,.27))
	item.locked=box(p,Vector3(0,2.97,0),Vector3(.65,.32,.65),alloy)
	item.unlocked=box(p,Vector3(0,2.97,0),Vector3(.65,.32,.65),Color("#fff6c1"),true)
	if design in ["deadwood","ember-vale","sunny-shores"]:
		for x in [-.32,.32]:
			for z in [-.32,.32]:box(p,Vector3(x,2.973,z),Vector3(.049,.35,.049),ink)
		box(p,Vector3(0,2.78,0),Vector3(.72,.055,.72),ink)
		box(p,Vector3(0,3.31,0),Vector3(.48,.16,.48),steel)
	else:
		box(p,Vector3(0,3.29,0),Vector3(.99,.068,.62),paint)
	item.light=OmniLight3D.new()
	item.light.position.y=2.7
	item.light.light_color=glow
	item.light.light_energy=7
	item.light.omni_range=13
	item.light.shadow_enabled=false
	p.add_child(item.light)

func setup(parent:Node3D)->void:
	mode=parent
	var world:=parent.get_parent()
	if world!=null and world.has_meta("design_colors"):
		var palette:PackedColorArray=world.get_meta("design_colors")
		design=world.get_meta("world_design")
		steel=palette[2]
		ink=palette[1]
		paint=palette[6]
		alloy=palette[4]
		glow=palette[5].lightened(.31) if design in ["frost-relay","signal-ridge","sunny-shores"] else palette[3].lightened(.45)
	for i in mode.mission.devices:
		var pair:Dictionary=mode.mission.devices[i]
		var rule:Dictionary=mode.mission.rules.events[i]
		var item:={"rule":rule,"source":Node3D.new(),"target":Node3D.new(),"active":false,"time":0.0}
		for key in ["source","target"]:
			var n:Node3D=item[key]
			n.name=(rule.trigger if key=="source" else rule.effect).capitalize()+"_%02d"%(i+1)
			n.position=pair[key]
			mode.add_child(n)
		var facing:Vector3=mode.mission.positions[0]-pair.source
		item.source.rotation.y=atan2(facing.x,facing.z)
		item.target.rotation.y=deg_to_rad(rule.angle)
		build_source(item)
		if rule.effect=="gate": build_gate(item)
		else: build_lamp(item)
		item.label=mark(item.source,1.92,"%s %02d"%[rule.trigger.to_upper(),i+1])
		item.goal=mark(item.target,3.82,"%s %02d"%[rule.effect.to_upper(),i+1])
		items[i]=item
	prompt=Label.new()
	prompt.name="InteractPrompt"
	prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	prompt.mouse_filter=Control.MOUSE_FILTER_IGNORE
	prompt.add_theme_color_override("font_color",Color("#ffdb84"))
	prompt.add_theme_constant_override("outline_size",6)
	prompt.add_theme_font_size_override("font_size",21)
	mode.hud.add_child(prompt)
	prompt.anchor_right=1
	prompt.anchor_top=.59
	prompt.anchor_bottom=.59
	prompt.hide()

func gate_progress(item:Dictionary,t:float)->void:
	for j in 6:
		item.panels[j].position.y=lerpf(2.69-.555*j,3.15,t)
	# The gate blocks the player and raycasts until there is headroom.
	item.door.collision_layer=0 if t>=.96 else 1

func set_state(item:Dictionary,on:bool)->void:
	item.active=on
	item.time=0.0
	item.lever.rotation.x=-.58 if on else .58
	item.on.visible=on
	item.off.visible=not on
	item.locked.visible=not on
	item.unlocked.visible=on
	item.label.visible=not on
	item.goal.visible=not on
	if item.has("light"): item.light.visible=on
	else: gate_progress(item,0)

func pause()->void:
	pending=-1
	focus=-1
	prompt.hide()

func reset()->void:
	pause()
	consumed=false
	for item in items.values(): set_state(item,false)

func request()->bool:
	if focus<0 or pending>=0: return false
	pending=focus
	return true

func nearest()->int:
	var pos:Vector3=mode.player.global_position
	var best:=REACH*REACH
	var found:=-1
	for i in items:
		var item:Dictionary=items[i]
		if item.active: continue
		var point:Vector3=item.source.global_position+Vector3.UP
		var distance:=pos.distance_squared_to(point)
		if distance>best: continue
		var query:=PhysicsRayQueryParameters3D.create(mode.player.get_node("Eyes").global_position,point,1,[mode.player.get_rid(),item.body.get_rid()])
		if not mode.get_world_3d().direct_space_state.intersect_ray(query).is_empty(): continue
		best=distance
		found=i
	return found

func tick(delta:float)->int:
	if consumed and not Input.is_physical_key_pressed(KEY_E): consumed=false
	for i in items:
		var item:Dictionary=items[i]
		if item.active and item.has("door") and item.time<OPEN_TIME:
			item.time=minf(OPEN_TIME,item.time+delta)
			gate_progress(item,smoothstep(0,OPEN_TIME,item.time))
	focus=nearest()
	var use:=pending
	pending=-1
	if use>=0 and use==focus:
		set_state(items[use],true)
		consumed=true
		focus=-1
		prompt.hide()
		return use
	prompt.visible=focus>=0
	if focus>=0:
		var r:Dictionary=items[focus].rule
		prompt.text="E   ·   "+("Start generator" if r.trigger=="generator" else "Flip switch")+"   ·   "+("Open gate" if r.effect=="gate" else "Turn on lamp")
	return -1
