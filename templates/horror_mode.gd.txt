extends Node3D
## Self-contained portable first playable mode. The exported scene stores only
## the initial mission, terrain graph and embedded resources; runtime state
## and HUD are rebuilt on entry.
var world_events:RefCounted
var sequence:RefCounted
@export var mission: Dictionary={}
@export var enemy_scene: PackedScene
@export var relay_mesh: ArrayMesh
@export var battery_mesh: ArrayMesh
@export var night_sky: Sky
@export var use_authored_environment:=false
const MAX_CHARGE:=36.0
const START_CHARGE:=25.0
const PICKUP_CHARGE:=22.0
const ENEMY_SPEED:=3.7
var player: CharacterBody3D
var eyes: Camera3D
var environment_node: WorldEnvironment
var day_environment: Environment
var experiment_home: Transform3D
var sun: DirectionalLight3D
var day_sun_energy: float
var day_sun_color: Color
var day_sun_shadows: bool
var torch: SpotLight3D
const ChaseNavigation=preload("res://scripts/chase_navigation.gd")
var graph:=AStar3D.new()
var navigation:=ChaseNavigation.new()
var positions: PackedVector3Array
var enemy: Node3D
var animation: AnimationPlayer
var path:=PackedVector3Array()
var path_cursor:=0
var path_goal:=-1
var batteries: Array[Node3D]=[]
var relay_indicator: MeshInstance3D
var extraction_indicator: MeshInstance3D
var initial_charge:=START_CHARGE
var battery_gain:=PICKUP_CHARGE
var threat_speed:=ENEMY_SPEED
var charge:=START_CHARGE
var light_on:=true
var relay_active:=false
const HOLD_RADIUS:=5.0
const USE_RADIUS:=2.3
var stage:="relay"
var hold_seconds:=0
var remaining:=0.0
var finish_at_relay:=false
var prep:Array[String]=[]
var next_stop:=0
var antenna:Node3D
var aerial:Node3D
var antenna_light:MeshInstance3D
var cabinet:Node3D
var door:Node3D
var fuse:Node3D
var cabinet_lamp:MeshInstance3D
var beam_stops_threat:=false
var outcome:="playing"
var hud: CanvasLayer
var objective_label: Label
var battery_label: Label
var charge_bar: ProgressBar
var interaction_label: Label
var result_label: Label
var draining:=false
var hud_timer:=0.0
var ready_ok:=false

func _ready() -> void:
	if mission.is_empty() or enemy_scene==null or relay_mesh==null or battery_mesh==null: return
	var rules: Dictionary=mission.get("rules",{})
	hold_seconds=int(rules.get("hold_seconds",0))
	finish_at_relay=rules.get("finish_at_relay",false)
	initial_charge=clampf(float(rules.get("start_charge",START_CHARGE)),5.0,36.0)
	battery_gain=clampf(float(rules.get("pickup_charge",PICKUP_CHARGE)),5.0,36.0)
	threat_speed=clampf(float(rules.get("enemy_speed",ENEMY_SPEED)),1.0,6.0)
	var world:=get_parent()
	player=world.get_node("Player")
	eyes=player.get_node("Eyes")
	experiment_home=player.home
	environment_node=world.get_node("Environment")
	sun=world.get_node("Sun")
	day_environment=environment_node.environment
	day_sun_energy=sun.light_energy
	day_sun_color=sun.light_color
	day_sun_shadows=sun.shadow_enabled
	if not use_authored_environment:
		var night:=day_environment.duplicate() as Environment
		night.background_mode=Environment.BG_COLOR
		night.background_color=Color("#050911")
		if night_sky!=null:
			night.background_mode=Environment.BG_SKY
			night.sky=night_sky
			night.background_energy_multiplier=.55
			night.fog_sky_affect=.45
		night.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		night.ambient_light_color=Color("#687a9f")
		night.ambient_light_energy=.04
		night.fog_enabled=true
		night.fog_light_color=Color("#101b2c")
		night.fog_density=.018
		environment_node.environment=night
		sun.light_energy=.045
		sun.light_color=Color("#91aada")
		sun.shadow_enabled=false
	torch=SpotLight3D.new()
	torch.name="Flashlight"
	torch.light_color=Color("#fcf2db")
	torch.light_energy=4.0
	torch.spot_range=28.0
	torch.spot_angle=36.0
	torch.spot_attenuation=1.2
	torch.shadow_enabled=true
	eyes.add_child(torch)
	positions=mission.positions
	reset_navigation()
	if rules.get("require_fuse",false):
		create_cabinet()
		prep.append("cabinet")
	if rules.get("link_antenna",false):
		create_antenna()
		prep.append("antenna")
	if rules.get("antenna_first",false): prep.reverse()
	# Relay radio on a visible pedestal;
	# extraction is a marker, not a new blocking building at the spawn.
	var relay:=Node3D.new()
	relay.name="Relay"
	relay.position=positions[int(mission.relay)]
	add_child(relay)
	var stand:=BoxMesh.new()
	stand.size=Vector3(.65,.85,.55)
	var pedestal:=mesh_node(relay,stand,Vector3(0,.425,0),Color("#353e47"))
	pedestal.name="Pedestal"
	var radio:=MeshInstance3D.new()
	radio.mesh=relay_mesh
	radio.scale=Vector3.ONE*2.7
	radio.position.y=.86
	relay.add_child(radio)
	relay_indicator=indicator(relay,Vector3(0,1.35,0),Color("#ed8041"),.13)
	var extraction:=Node3D.new()
	extraction.name="Extraction"
	extraction.position=positions[mission.get("extraction",0)]
	add_child(extraction)
	var ring:=TorusMesh.new()
	ring.inner_radius=1.05
	ring.outer_radius=1.22
	extraction_indicator=mesh_node(extraction,ring,Vector3(0,.09,0),Color("#486fa6"),true)
	for i in mission.batteries:
		var pickup:=Node3D.new()
		pickup.name="Battery_%d"%batteries.size()
		pickup.position=positions[i]
		add_child(pickup)
		var model:=MeshInstance3D.new()
		model.mesh=battery_mesh
		model.position.y=.06
		model.scale=Vector3.ONE*3.5
		pickup.add_child(model)
		indicator(pickup,Vector3(0,.35,0),Color("#92eeb8"),.075)
		batteries.append(pickup)
	enemy=Node3D.new()
	enemy.name="Threat"
	add_child(enemy)
	var actor:=enemy_scene.instantiate() as Node3D
	enemy.add_child(actor)
	for found in actor.find_children("*","AnimationPlayer",true,false):
		animation=found
		break
	if animation!=null:
		for anim in ["ZombieIdle","ZombieWalk"]:
			if animation.has_animation(anim): animation.get_animation(anim).loop_mode=Animation.LOOP_LINEAR
	if mission.has("objectives"):
		sequence=load("res://scripts/mission_sequence.gd").new()
		sequence.setup(self,mission)
	create_hud()
	if mission.get("rules",{}).has("events"):
		world_events=load("res://scripts/world_events.gd").new()
		world_events.setup(self,"horror")
	ready_ok=true
	restart()

func part(parent:Node3D,center:Vector3,size:Vector3,color:Color,glow:=false) -> MeshInstance3D:
	var box:=BoxMesh.new()
	box.size=size
	return mesh_node(parent,box,center,color,glow)

func create_antenna() -> void:
	antenna=Node3D.new()
	antenna.name="FieldAntenna"
	antenna.position=positions[int(mission.antenna)]
	add_child(antenna)
	var aim:=positions[int(mission.relay)]-antenna.position
	antenna.rotation.y=atan2(aim.x,aim.z)
	var steel:=Color("#638293")
	part(antenna,Vector3(0,.35,0),Vector3(.52,.9,.52),Color("#203341"))
	part(antenna,Vector3(0,1.32,0),Vector3(.1,1.35,.1),steel)
	part(antenna,Vector3(0,.85,0),Vector3(.48,.22,.38),steel)
	antenna_light=indicator(antenna,Vector3(0,1.15,0),Color("#5edaff"),.12)
	aerial=Node3D.new()
	aerial.position.y=1.98
	antenna.add_child(aerial)
	part(aerial,Vector3.ZERO,Vector3(.065,.065,1.55),steel)
	for i in 5:
		part(aerial,Vector3(0,0,-.68+i*.34),Vector3(1.16-i*.14,.045,.045),steel)
	indicator(aerial,Vector3(0,0,.79),Color("#85d9ff"),.05)

func select_stop() -> void:
	if sequence!=null:
		stage=sequence.kind
		return
	stage=prep[next_stop] if next_stop<prep.size() else "relay"

func next_objective()->void:
	if sequence!=null: sequence.advance()
	select_stop()

func create_cabinet() -> void:
	cabinet=Node3D.new()
	cabinet.name="SupplyCabinet"
	cabinet.position=positions[int(mission.cabinet)]
	add_child(cabinet)
	var facing:=positions[0]-cabinet.position
	cabinet.rotation.y=atan2(facing.x,facing.z)
	var steel:=Color("#485c69")
	var amber:=Color("#ffc354")
	part(cabinet,Vector3(0,.27,0),Vector3(.34,.66,.33),steel)
	part(cabinet,Vector3(0,1,-.18),Vector3(.80,.88,.06),Color("#142532"))
	for side in [-1,1]:
		part(cabinet,Vector3(.38*side,1,0),Vector3(.05,.88,.4),steel)
		part(cabinet,Vector3(0,1+.42*side,0),Vector3(.8,.05,.4),steel)
	door=Node3D.new()
	door.name="DoorHinge"
	door.position=Vector3(-.4,1,.22)
	cabinet.add_child(door)
	part(door,Vector3(.4,0,0),Vector3(.8,.86,.06),Color("#ba5e26"))
	part(door,Vector3(.69,0,.06),Vector3(.045,.23,.08),steel)
	for i in 3:
		part(door,Vector3(.35,.25-i*.07,.034),Vector3(.41,.026,.01),Color("#202937"))
	part(door,Vector3(.35,-.18,.035),Vector3(.28,.055,.01),amber,true)
	fuse=Node3D.new()
	fuse.name="Fuse"
	cabinet.add_child(fuse)
	part(fuse,Vector3(0,1,0),Vector3(.12,.33,.13),amber,true)
	for y in [.81,1.19]:
		part(fuse,Vector3(0,y,0),Vector3(.16,.09,.16),Color("#cedde9"))
	cabinet_lamp=indicator(cabinet,Vector3(0,1.52,0),amber,.085)

func mesh_node(parent: Node3D,mesh: Mesh,p: Vector3,color: Color,glow:=false) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=.9
	if glow:
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled=true
		mat.emission=color
	node.mesh=mesh
	node.material_override=mat
	node.position=p
	parent.add_child(node)
	return node

func indicator(parent: Node3D,p: Vector3,color: Color,radius: float) -> MeshInstance3D:
	var sphere:=SphereMesh.new()
	sphere.radius=radius
	sphere.height=radius*2.0
	return mesh_node(parent,sphere,p,color,true)

func set_indicator(node: MeshInstance3D,color: Color) -> void:
	var mat:=node.material_override as StandardMaterial3D
	mat.albedo_color=color
	mat.emission=color

func label(parent: Control,text: String,size: int,color:=Color.WHITE) -> Label:
	var l:=Label.new()
	l.text=text
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	l.add_theme_color_override("font_outline_color",Color("#080e17"))
	l.add_theme_constant_override("outline_size",5)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func create_hud() -> void:
	hud=CanvasLayer.new()
	hud.layer=5
	add_child(hud)
	var content:=Control.new()
	content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var info:=VBoxContainer.new()
	info.position=Vector2(26,76)
	info.custom_minimum_size=Vector2(300,0)
	info.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_child(info)
	objective_label=label(info,"",21)
	battery_label=label(info,"",15,Color("#d4e4f0"))
	charge_bar=ProgressBar.new()
	charge_bar.max_value=MAX_CHARGE
	charge_bar.show_percentage=false
	charge_bar.custom_minimum_size=Vector2(230,9)
	charge_bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	info.add_child(charge_bar)
	interaction_label=label(info,"",16,Color("#eaf5ee"))
	result_label=label(content,"",34)
	result_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	result_label.offset_left=-290
	result_label.offset_right=290
	result_label.offset_top=-55
	result_label.offset_bottom=55
	result_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var controls:=label(content,"WASD  •  Shift sprint  •  Space jump  •  F flashlight  •  E interact  •  R restart  •  Esc release",16)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	controls.offset_left=26
	controls.offset_top=-36
	controls.offset_right=1000
	controls.offset_bottom=-8

func reset_navigation()->void:
	graph=AStar3D.new()
	for i in positions.size(): graph.add_point(i,positions[i])
	var edges: PackedInt32Array=mission.edges
	for i in range(0,edges.size(),2):
		if not graph.are_points_connected(edges[i],edges[i+1]): graph.connect_points(edges[i],edges[i+1])
	navigation=ChaseNavigation.new()
	navigation.configure(get_parent(),player,graph,mission)

func restart() -> void:
	if not ready_ok: return
	if world_events!=null: world_events.restart()
	if sequence!=null: sequence.restart()
	if navigation.request!=navigation.INVALID:reset_navigation()
	charge=initial_charge
	light_on=true
	relay_active=false
	next_stop=0
	select_stop()
	if antenna!=null:
		aerial.rotation.y=PI*.5
		set_indicator(antenna_light,Color("#5edaff"))
	remaining=hold_seconds
	beam_stops_threat=false
	draining=false
	hud_timer=0
	extraction_indicator.visible=not finish_at_relay
	if cabinet!=null:
		door.rotation.y=0
		fuse.show()
		cabinet_lamp.show()
	outcome="playing"
	player.enabled=true
	var mission_home:=experiment_home
	mission_home.origin=positions[0]+Vector3.UP*1.1
	player.home=mission_home
	player.reset_player()
	enemy.position=positions[int(mission.enemy)]
	path.clear()
	path_cursor=0
	path_goal=-1
	for pickup in batteries: pickup.show()
	set_indicator(relay_indicator,Color("#ed8041"))
	set_indicator(extraction_indicator,Color("#486fa6"))
	torch.visible=true
	set_animation(false)
	result_label.text=""
	update_hud()

func stop() -> void:
	if world_events!=null: world_events.restore()
	if not ready_ok: return
	environment_node.environment=day_environment
	sun.light_energy=day_sun_energy
	sun.light_color=day_sun_color
	sun.shadow_enabled=day_sun_shadows
	if is_instance_valid(torch):
		torch.hide()
		torch.queue_free()
	player.enabled=true
	player.home=experiment_home
	player.reset_player()
	ready_ok=false

func _input(event: InputEvent) -> void:
	if ready_ok and world_events!=null and outcome=="playing" and world_events.try_device(event):
		get_viewport().set_input_as_handled()
		return
	if not ready_ok or not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode==KEY_R:
		restart()
		get_viewport().set_input_as_handled()
		return
	if outcome!="playing" or Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED: return
	if event.keycode==KEY_F:
		toggle_light()
		get_viewport().set_input_as_handled()
	elif event.keycode==KEY_E:
		interact()
		get_viewport().set_input_as_handled()

func toggle_light() -> void:
	if outcome!="playing": return
	light_on=not light_on and charge>0.0
	torch.visible=light_on
	update_hud()

func near(p: Vector3,radius: float) -> bool:
	var pos:=player.global_position-Vector3.UP*1.0
	return pos.distance_to(p)<=radius

func target_position() -> Vector3:
	if stage in ["reach","hold"]: return sequence.target
	match stage:
		"antenna","aligning": return antenna.position
		"cabinet","fuse": return cabinet.position
		"extract": return positions[mission.get("extraction",0)]
	return positions[int(mission.relay)]

func unobstructed(point:Vector3) -> bool:
	var ray:=PhysicsRayQueryParameters3D.create(eyes.global_position,point,1,[player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func can_use() -> bool:
	if stage in ["transmit","aligning","reach","hold"] or not near(target_position(),USE_RADIUS): return false
	if stage=="fuse" and door.rotation.y> -1.5: return false
	return unobstructed(target_position()+Vector3.UP)

func interact() -> void:
	if outcome!="playing" or not can_use(): return
	match stage:
		"antenna":
			stage="aligning"
		"cabinet":
			stage="fuse"
			player.play_game_event("objective")
		"fuse":
			fuse.hide()
			cabinet_lamp.hide()
			next_stop+=1
			next_objective()
			player.play_game_event("pickup")
		"relay":
			if hold_seconds>0:
				stage="transmit"
				set_indicator(relay_indicator,Color("#ff4343"))
				player.play_game_event("objective")
			else: complete_relay()
		"extract":
			if sequence!=null: sequence.advance()
			finish("escaped")
	update_hud()

func complete_relay() -> void:
	relay_active=true
	if world_events!=null: world_events.milestone(positions[mission.relay])
	set_indicator(relay_indicator,Color("#97e8b2"))
	if sequence!=null: sequence.advance()
	if finish_at_relay:
		finish("escaped")
	else:
		stage=sequence.kind if sequence!=null else "extract"
		set_indicator(extraction_indicator,Color("#97e8b2"))
		player.play_game_event("objective")

func in_beam() -> bool:
	if not light_on: return false
	var chest:=enemy.global_position+Vector3.UP*1.1
	var offset:=chest-eyes.global_position
	if offset.length_squared()>torch.spot_range*torch.spot_range: return false
	if -eyes.global_basis.z.dot(offset.normalized())<cos(deg_to_rad(torch.spot_angle)): return false
	return unobstructed(chest)

func finish(value: String) -> void:
	if outcome!="playing": return
	outcome=value
	draining=false
	player.enabled=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	set_animation(false)
	player.play_game_event("objective" if value=="escaped" else "failure")
	var win_title:="SIGNAL SENT" if finish_at_relay else "YOU ESCAPED"
	var loss_title:="CAUGHT AT THE RELAY" if stage=="transmit" else "CAUGHT IN THE DARK"
	result_label.text=win_title+"\nR — restart" if value=="escaped" else loss_title+"\nR — retry"
	update_hud()

func set_animation(moving: bool) -> void:
	if animation==null: return
	var wanted:="ZombieWalk" if moving else "ZombieIdle"
	if animation.has_animation(wanted) and animation.current_animation!=wanted: animation.play(wanted,.12)

func _physics_process(delta: float) -> void:
	if not ready_ok: return
	advance(delta,Input.mouse_mode==Input.MOUSE_MODE_CAPTURED)

func advance(delta: float,active: bool) -> void:
	if outcome!="playing": return
	var pause_changed:=draining!=active
	draining=active
	hud_timer+=delta
	if not active:
		if world_events!=null: world_events.pause_devices()
		if pause_changed: player.stop_enemy_audio()
		set_animation(false)
		if pause_changed or hud_timer>=.1:
			hud_timer=0
			update_hud()
		return
	if world_events!=null: world_events.tick(delta)
	if light_on:
		charge=maxf(0.0,charge-delta)
		if charge<=0.0: light_on=false
	torch.visible=light_on
	for pickup in batteries:
		if pickup.visible and charge<MAX_CHARGE-.5 and near(pickup.position,1.25):
			pickup.hide()
			charge=minf(MAX_CHARGE,charge+battery_gain)
			player.play_game_event("pickup")
	var audio:Node=player.event_audio()
	var before:=enemy.global_position
	if stage in ["reach","hold"] and sequence.tick(player.global_position-Vector3.UP,delta):
		next_objective()
		player.play_game_event("objective")
		update_hud()
	if stage=="aligning":
		aerial.rotation.y=move_toward(aerial.rotation.y,0.0,delta*2.0)
		if is_zero_approx(aerial.rotation.y):
			set_indicator(antenna_light,Color("#97e8b2"))
			next_stop+=1
			next_objective()
			player.play_game_event("objective")
			update_hud()
	if stage=="fuse":
		door.rotation.y=move_toward(door.rotation.y,-1.7,delta*5.0)
	# The relay noise draws the threat even in light. A blocked or averted
	# beam offers no protection until the transmission is complete.
	beam_stops_threat=stage=="transmit" and in_beam()
	if not light_on or (stage=="transmit" and not beam_stops_threat):
		move_enemy(delta)
		if enemy.position.distance_to(player.global_position-Vector3.UP*1.0)<1.2 and clear_capture():
			finish("caught")
			return
	else:
		set_animation(false)
	if audio!=null:
		audio.begin_enemy_frame(delta)
		audio.tick_enemy(enemy,player,delta,before.distance_to(enemy.global_position))
	if stage=="transmit" and near(target_position(),HOLD_RADIUS):
		remaining=maxf(0.0,remaining-delta)
		if is_zero_approx(remaining):
			remaining=0.0
			complete_relay()
			update_hud()
			return
	if pause_changed or hud_timer>=.1:
		hud_timer=0
		update_hud()

func clear_capture() -> bool:
	var query:=PhysicsRayQueryParameters3D.create(enemy.global_position+Vector3.UP*.9,player.global_position,1,[player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func move_enemy(delta: float) -> void:
	var foot:=player.global_position-Vector3.UP
	var from:=navigation.closest(enemy.position)
	var to:=navigation.advance(foot,delta)
	var target: Vector3
	if from==to and foot.distance_to(enemy.position)<2.1 and absf(foot.y-enemy.position.y)<.8 and clear_capture() and navigation.safe_step(enemy.position,enemy.position.move_toward(foot,threat_speed*delta)):
		target=foot
		path.clear()
		path_cursor=0
	else:
		# Never replan from the nearest node while traversing an edge:
		# that can send the enemy backwards every few frames.
		var at_waypoint := path_cursor>0 and path_cursor<=path.size() and enemy.position.distance_to(path[path_cursor-1])<.10
		if path.is_empty() or (path_cursor>=path.size() and to!=path_goal) or (to!=path_goal and at_waypoint):
			path=graph.get_point_path(from,to)
			path_goal=to
			path_cursor=0
			if path.size()>1 and enemy.position.distance_to(path[0])<.15: path_cursor=1
		if path_cursor>=path.size():
			set_animation(false)
			return
		target=path[path_cursor]
	var difference:=target-enemy.position
	if difference.length()<.10:
		path_cursor+=1
		set_animation(false)
		return
	var horizontal:=Vector3(difference.x,0,difference.z)
	if horizontal.length_squared()>.001:
		enemy.rotation.y=atan2(horizontal.x,horizontal.z)
	enemy.position=enemy.position.move_toward(target,threat_speed*delta)
	set_animation(true)

func bearing(offset:Vector3) -> String:
	var local:=player.global_basis.inverse()*Vector3(offset.x,0,offset.z).normalized()
	if local.z<-.6: return "↑"
	if local.z>.6: return "↓"
	return "→" if local.x>0 else "←"

func update_hud() -> void:
	if not is_instance_valid(objective_label): return
	var target:=target_position()
	var offset:=target-player.global_position
	var flat:=Vector3(offset.x,0,offset.z)
	var goal:="Activate the relay"
	var prompt:="[E]  Install fuse and activate" if cabinet!=null else "[E]  Activate relay"
	match stage:
		"antenna","aligning":
			goal="Link the antenna" if stage=="antenna" else "Aligning antenna…"
			prompt="[E]  Align antenna with relay"
		"cabinet":
			goal="Find the fuse cabinet"
			prompt="[E]  Open cabinet"
		"fuse":
			goal="Take the fuse"
			prompt="[E]  Take fuse"
		"transmit":
			goal="Hold the relay  ·  %d s"%ceili(remaining)
		"extract":
			goal="Return to extraction"
			prompt="[E]  Escape"
	if outcome!="playing":
		objective_label.text=""
	elif stage=="transmit" and near(target,HOLD_RADIUS):
		var threat:=enemy.global_position-player.global_position
		objective_label.text=goal+"   ·   Threat %s  %d m"%[bearing(threat),roundi(Vector2(threat.x,threat.z).length())]
	else:
		objective_label.text="%s  %s  ·  %d m"%[bearing(flat),goal,roundi(flat.length())]
	if sequence!=null and outcome=="playing":
		if stage in ["reach","hold"]: objective_label.text=sequence.heading()+"  ·  "+sequence.hint(player)
		else: objective_label.text=sequence.prefix()+objective_label.text
	battery_label.text="FLASHLIGHT %s  ·  %d%%  ·  %d batteries remaining"%[("ON" if light_on else "OFF"),roundi(charge/MAX_CHARGE*100),batteries.filter(func(b):return b.visible).size()]
	charge_bar.value=charge
	if outcome!="playing":
		interaction_label.text=""
	elif not draining:
		interaction_label.text="Click to resume"
	elif stage in ["reach","hold"]:
		interaction_label.text="Move inside the gold ring" if stage=="reach" else "Stay near the gold ring"
	elif stage=="transmit":
		var guidance:="Threat held in beam" if beam_stops_threat else "Aim your flashlight at the threat"
		if not light_on: guidance="Press F for light" if charge>0 else "Find a battery"
		interaction_label.text=("Stay within 5 m" if near(target,HOLD_RADIUS) else "Signal paused  ·  Return within 5 m")+"  ·  "+guidance
	elif can_use():
		interaction_label.text=prompt
	elif stage=="relay" and cabinet!=null:
		interaction_label.text="Fuse collected  ·  Bring it to the relay"
	elif stage=="aligning":
		interaction_label.text="Establishing radio link…"
	elif next_stop<prep.size() and near(positions[int(mission.relay)],USE_RADIUS):
		interaction_label.text="Relay locked  ·  "+goal
	elif stage=="antenna" and cabinet!=null and not fuse.visible:
		interaction_label.text="Fuse collected  ·  Link the antenna next"
	elif not light_on:
		interaction_label.text="The threat moves in the dark."
	else:
		interaction_label.text=""
