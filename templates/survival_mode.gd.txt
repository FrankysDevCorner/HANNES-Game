extends Node3D
## Portable fictional survival expedition. All runtime objects are recreated
## from embedded assets and an immutable deterministic mission on startup.
var world_events:RefCounted
var sequence:RefCounted
@export var mission: Dictionary={}
@export var food_mesh: ArrayMesh
@export var water_mesh: ArrayMesh
@export var wood_mesh: ArrayMesh
@export var camp_mesh: ArrayMesh
@export var fire_mesh: ArrayMesh
const DURATION:=120.0
const WOOD_REQUIRED:=3
const MAX_STOCK:=3
const START_FOOD:=70.0
const START_WATER:=65.0
const FOOD_DRAIN:=1.0
const WATER_DRAIN:=1.35
const EAT_GAIN:=35.0
const DRINK_GAIN:=40.0
const INTERACT_RANGE:=1.8
const MAX_HEALTH:=100.0
var player: CharacterBody3D
var experiment_home: Transform3D
var positions: PackedVector3Array
var pickups: Array[Dictionary]=[]
var camp: Node3D
var camp_unlit: MeshInstance3D
var camp_lit: MeshInstance3D
var camp_light: OmniLight3D
var camp_marker: Label3D
var duration:=DURATION
var wood_required:=WOOD_REQUIRED
var food_rate:=FOOD_DRAIN
var water_rate:=WATER_DRAIN
var health:=MAX_HEALTH
var food:=START_FOOD
var water:=START_WATER
var food_stock:=0
var water_stock:=0
var wood_stock:=0
var elapsed:=0.0
var fire_lit:=false
var active:=false
var ready_ok:=false
var outcome:="playing"
var pending: Array[String]=[]
var feedback:=""
var feedback_time:=0.0
var hud_timer:=0.0
var hud: CanvasLayer
var objective_label: Label
var direction_label: Label
var timer_label: Label
var meters: Dictionary={}
var inventory_label: Label
var prompt_label: Label
var result_label: Label
var damage_overlay: ColorRect

func _ready() -> void:
	if mission.is_empty() or food_mesh==null or water_mesh==null or wood_mesh==null or camp_mesh==null or fire_mesh==null: return
	positions=mission.get("positions",PackedVector3Array())
	if positions.is_empty() or not mission.has("camp") or int(mission.camp)<1 or int(mission.camp)>=positions.size(): return
	var rules: Dictionary=mission.get("rules",{})
	duration=clampf(float(rules.get("duration",DURATION)),30.0,180.0)
	wood_required=clampi(int(rules.get("wood_required",WOOD_REQUIRED)),1,6)
	food_rate=clampf(float(rules.get("food_drain",FOOD_DRAIN)),.4,1.4)
	water_rate=clampf(float(rules.get("water_drain",WATER_DRAIN)),.5,1.75)
	player=get_parent().get_node("Player")
	experiment_home=player.home
	create_camp(int(mission.camp))
	for index in mission.wood: create_pickup(int(index),"wood",wood_mesh,Color("#edc88f"))
	for index in mission.food: create_pickup(int(index),"food",food_mesh,Color("#a8e7ae"))
	for index in mission.water: create_pickup(int(index),"water",water_mesh,Color("#86d7ed"))
	if mission.has("objectives"):
		sequence=load("res://scripts/mission_sequence.gd").new()
		sequence.setup(self,mission)
	create_hud()
	if mission.get("rules",{}).has("events"):
		world_events=load("res://scripts/world_events.gd").new()
		world_events.setup(self,"survival")
	ready_ok=true
	restart()

func fitted_visual(parent: Node3D,mesh: ArrayMesh,size: float) -> MeshInstance3D:
	var visual:=MeshInstance3D.new()
	visual.mesh=mesh
	var bounds:=mesh.get_aabb()
	var factor:=size/maxf(.001,maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z)))
	visual.scale=Vector3.ONE*factor
	var pivot:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	visual.position=-(pivot*factor)
	parent.add_child(visual)
	return visual

func location_marker(parent: Node3D,caption: String,height: float,color: Color) -> Label3D:
	var label:=Label3D.new()
	label.text=caption
	label.position.y=height
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.007
	label.font_size=32
	label.outline_size=8
	label.modulate=color
	parent.add_child(label)
	return label

func create_camp(index: int) -> void:
	camp=Node3D.new()
	camp.name="SignalFire"
	camp.position=positions[index]
	add_child(camp)
	camp_unlit=fitted_visual(camp,camp_mesh,1.2)
	camp_lit=fitted_visual(camp,fire_mesh,1.5)
	camp_light=OmniLight3D.new()
	camp_light.position.y=.6
	camp_light.light_color=Color("#ffb15e")
	camp_light.light_energy=1.5
	camp_light.omni_range=5.5
	camp_light.shadow_enabled=false
	camp.add_child(camp_light)
	camp_marker=location_marker(camp,"SIGNAL FIRE",1.65,Color("#ffdb9d"))

func create_pickup(index: int,kind: String,mesh: ArrayMesh,color: Color) -> void:
	var node:=Node3D.new()
	node.name=kind.capitalize()+"_%02d"%(pickups.size()+1)
	node.position=positions[index]
	add_child(node)
	var pad:=MeshInstance3D.new()
	var disc:=CylinderMesh.new()
	disc.top_radius=.32
	disc.bottom_radius=.32
	disc.height=.045
	pad.mesh=disc
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	pad.material_override=mat
	pad.position.y=.025
	node.add_child(pad)
	var visual:=fitted_visual(node,mesh,.55 if kind=="wood" else .42)
	visual.position.y+=.07
	location_marker(node,kind.to_upper(),.68,color)
	pickups.append({"node":node,"kind":kind,"index":index})

func hud_label(parent: Node,caption: String,size: int,color:=Color.WHITE) -> Label:
	var label:=Label.new()
	label.text=caption
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	label.add_theme_color_override("font_outline_color",Color("#111b22"))
	label.add_theme_constant_override("outline_size",6)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func make_meter(parent: Node,key: String,color: Color) -> void:
	var label:=hud_label(parent,"",17,color)
	var bar:=ProgressBar.new()
	bar.max_value=100
	bar.show_percentage=false
	bar.custom_minimum_size=Vector2(230,10)
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var fill:=StyleBoxFlat.new()
	fill.bg_color=color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill",fill)
	parent.add_child(bar)
	meters[key]={"label":label,"bar":bar}

func create_hud() -> void:
	hud=CanvasLayer.new()
	hud.layer=5
	add_child(hud)
	var content:=Control.new()
	content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_overlay=ColorRect.new()
	damage_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	damage_overlay.color=Color(1,.15,.13,0)
	content.add_child(damage_overlay)
	damage_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var objective:=VBoxContainer.new()
	objective.mouse_filter=Control.MOUSE_FILTER_IGNORE
	objective.position=Vector2(26,76)
	content.add_child(objective)
	objective_label=hud_label(objective,"",23,Color("#ffe3a8"))
	direction_label=hud_label(objective,"",17)
	timer_label=hud_label(content,"",23,Color("#dce8f4"))
	timer_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	timer_label.offset_left=-290
	timer_label.offset_right=-24
	timer_label.offset_top=76
	timer_label.offset_bottom=112
	timer_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var stats:=VBoxContainer.new()
	stats.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("separation",3)
	content.add_child(stats)
	stats.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	stats.offset_left=26
	stats.offset_right=260
	stats.offset_top=-184
	stats.offset_bottom=-48
	make_meter(stats,"HEALTH",Color("#b3ead1"))
	make_meter(stats,"FOOD",Color("#dce5a4"))
	make_meter(stats,"WATER",Color("#86d7ed"))
	inventory_label=hud_label(content,"",19)
	inventory_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	inventory_label.offset_left=-300
	inventory_label.offset_right=-24
	inventory_label.offset_top=-154
	inventory_label.offset_bottom=-48
	inventory_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	prompt_label=hud_label(content,"",20,Color("#fff0ba"))
	prompt_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt_label.offset_left=-350
	prompt_label.offset_right=350
	prompt_label.offset_top=48
	prompt_label.offset_bottom=91
	prompt_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	result_label=hud_label(content,"",32)
	result_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	result_label.offset_left=-360
	result_label.offset_right=360
	result_label.offset_top=-62
	result_label.offset_bottom=45
	result_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var controls:=hud_label(content,"WASD  •  Shift sprint  •  Space jump  •  E collect / light  •  Q eat  •  F drink  •  R restart  •  Esc pause",16)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	controls.offset_left=26
	controls.offset_right=-26
	controls.offset_top=-36
	controls.offset_bottom=-8

func set_fire(value: bool) -> void:
	fire_lit=value
	camp_unlit.visible=not value
	camp_lit.visible=value
	camp_light.visible=value
	camp_marker.text="SIGNAL FIRE LIT" if value else "SIGNAL FIRE"

func restart() -> void:
	if not ready_ok: return
	if world_events!=null: world_events.restart()
	if sequence!=null: sequence.restart()
	health=MAX_HEALTH
	food=START_FOOD
	water=START_WATER
	food_stock=0
	water_stock=0
	wood_stock=0
	elapsed=0.0
	feedback=""
	feedback_time=0.0
	hud_timer=0.0
	pending.clear()
	outcome="playing"
	active=false
	var home:=experiment_home
	home.origin=positions[0]+Vector3.UP*1.1
	player.home=home
	player.enabled=true
	player.reset_player()
	for pickup in pickups: pickup.node.show()
	set_fire(false)
	result_label.text=""
	update_hud()

func stop() -> void:
	if world_events!=null: world_events.restore()
	if not ready_ok: return
	ready_ok=false
	pending.clear()
	player.enabled=true
	player.home=experiment_home
	player.reset_player()

func _input(event: InputEvent) -> void:
	if ready_ok and world_events!=null and outcome=="playing" and world_events.try_device(event):
		get_viewport().set_input_as_handled()
		return
	if not ready_ok or not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode==KEY_R:
		restart()
		get_viewport().set_input_as_handled()
		return
	if event.keycode in [KEY_E,KEY_Q,KEY_F]:
		if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and outcome=="playing":
			if pending.size()<3:
				pending.append("interact" if event.keycode==KEY_E else ("eat" if event.keycode==KEY_Q else "drink"))
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if ready_ok: advance(delta,Input.mouse_mode==Input.MOUSE_MODE_CAPTURED)

func player_foot() -> Vector3:
	return player.global_position-Vector3.UP*1.0

func closest_pickup(kind: String="",max_distance: float=INF) -> Dictionary:
	var foot:=player_foot()
	var best: Dictionary={}
	var distance:=max_distance
	for pickup in pickups:
		if not pickup.node.visible or (not kind.is_empty() and pickup.kind!=kind): continue
		var d: float=foot.distance_to(pickup.node.global_position)
		if d<=distance:
			distance=d
			best=pickup
	return best

func notify(message: String) -> void:
	feedback=message
	feedback_time=2.0

func use_food() -> bool:
	if outcome!="playing" or food_stock<=0 or food>=100.0:
		notify("No food in backpack" if food_stock<=0 else "Food meter full")
		return false
	food_stock-=1
	food=minf(100.0,food+EAT_GAIN)
	notify("Food restored")
	return true

func use_water() -> bool:
	if outcome!="playing" or water_stock<=0 or water>=100.0:
		notify("No water in backpack" if water_stock<=0 else "Water meter full")
		return false
	water_stock-=1
	water=minf(100.0,water+DRINK_GAIN)
	notify("Water restored")
	return true

func interact() -> bool:
	if outcome!="playing": return false
	var pickup:=closest_pickup("",INTERACT_RANGE)
	var camp_distance:=player_foot().distance_to(camp.global_position)
	if camp_distance<=INTERACT_RANGE and (pickup.is_empty() or camp_distance<=player_foot().distance_to(pickup.node.global_position)):
		if fire_lit:
			notify("Signal fire is lit")
			return false
		if wood_stock<wood_required:
			notify("Need %d more wood"%(wood_required-wood_stock))
			return false
		wood_stock-=wood_required
		set_fire(true)
		if world_events!=null: world_events.milestone(positions[mission.camp])
		notify("Signal fire lit")
		if sequence==null and elapsed>=duration: finish("victory")
		else: player.play_game_event("objective")
		return true
	if pickup.is_empty():
		notify("Move closer to a supply or the signal fire")
		return false
	match pickup.kind:
		"food":
			if food_stock>=MAX_STOCK:
				notify("Food backpack full");return false
			food_stock+=1
		"water":
			if water_stock>=MAX_STOCK:
				notify("Water backpack full");return false
			water_stock+=1
		"wood":
			if wood_stock>=wood_required:
				notify("Already have enough wood");return false
			wood_stock+=1
	pickup.node.hide()
	player.play_game_event("pickup")
	notify("%s collected"%str(pickup.kind).capitalize())
	return true

func advance(delta: float,is_active: bool) -> void:
	if not ready_ok or outcome!="playing": return
	var was_active:=active
	active=is_active
	if not active:
		if world_events!=null: world_events.pause_devices()
		pending.clear()
		if was_active: update_hud()
		return
	if world_events!=null: world_events.tick(delta)
	for command in pending:
		if outcome!="playing": break
		match command:
			"interact": interact()
			"eat": use_food()
			"drink": use_water()
	pending.clear()
	if outcome!="playing": return
	elapsed+=delta
	food=maxf(0.0,food-food_rate*delta)
	water=maxf(0.0,water-water_rate*delta)
	if food<=0.0 or water<=0.0:
		var loss:=(5.0 if food<=0.0 else 0.0)+(7.0 if water<=0.0 else 0.0)
		health=maxf(0.0,health-loss*delta)
	elif fire_lit and food>40.0 and water>40.0 and player_foot().distance_to(camp.global_position)<3.0:
		health=minf(MAX_HEALTH,health+1.4*delta)
	if health<=0.0:
		finish("defeat")
		return
	if sequence!=null:
		var met:bool=sequence.tick(player_foot(),delta)
		match sequence.kind:
			"fire": met=fire_lit
			"rescue": met=elapsed>=duration
			"collect":
				for item in pickups:
					if item.index==sequence.current.index: met=not item.node.visible
		if met:
			sequence.advance()
			if sequence.done():
				finish("victory")
				return
			player.play_game_event("objective")
			update_hud()
	elif fire_lit and elapsed>=duration:
		finish("victory")
		return
	feedback_time=maxf(0.0,feedback_time-delta)
	hud_timer+=delta
	if not was_active or hud_timer>=.12:
		hud_timer=0.0
		update_hud()

func finish(result: String) -> void:
	if outcome!="playing": return
	outcome=result
	active=false
	player.enabled=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	player.play_game_event("objective" if result=="victory" else "failure")
	result_label.text=("MISSION COMPLETE\nR — new expedition" if sequence!=null else "RESCUE SIGNAL RECEIVED\nR — new expedition") if result=="victory" else "EXPEDITION FAILED\nR — retry"
	update_hud()

func compass(target: Vector3) -> String:
	var offset:=target-player_foot()
	var local:=player.global_basis.inverse()*Vector3(offset.x,0,offset.z).normalized()
	var arrow:="↑" if local.z<-.6 else ("↓" if local.z>.6 else ("→" if local.x>0 else "←"))
	return "%s  ·  %d m"%[arrow,roundi(offset.length())]

func update_hud() -> void:
	if not is_instance_valid(objective_label): return
	objective_label.text="SIGNAL FIRE LIT  ·  SURVIVE" if fire_lit else ("COLLECT WOOD  ·  %d / %d"%[wood_stock,wood_required] if wood_stock<wood_required else "LIGHT THE SIGNAL FIRE  [E]")
	var target: Vector3=camp.global_position
	var target_name:="Signal fire"
	var kind:=""
	if water<40.0 and water_stock==0: kind="water"
	elif food<40.0 and food_stock==0: kind="food"
	elif wood_stock<wood_required and not fire_lit: kind="wood"
	if not kind.is_empty():
		var nearest:=closest_pickup(kind)
		if not nearest.is_empty():
			target=nearest.node.global_position
			target_name=kind.capitalize()
	direction_label.text="%s  %s"%[target_name,compass(target)]
	if sequence!=null:
		timer_label.visible=mission.rules.sequence.has("rescue")
		objective_label.text=sequence.heading()
		if sequence.kind=="fire" and wood_stock<wood_required:
			var log_pickup:=closest_pickup("wood")
			if not log_pickup.is_empty(): direction_label.text="Collect wood  ·  %d / %d  ·  %s"%[wood_stock,wood_required,compass(log_pickup.node.global_position)]
		else:
			direction_label.text=sequence.hint(player)
			if sequence.kind=="rescue": direction_label.text="Keep your health above zero"
	if not active and outcome=="playing": direction_label.text+="  ·  Click to resume"
	var seconds:=maxi(0,ceili(duration-elapsed))
	timer_label.text="RESCUE IN  %02d:%02d"%[seconds/60,seconds%60] if seconds>0 else ("RESCUE READY" if not fire_lit else "RESCUE")
	for key in meters:
		var value: float=health if key=="HEALTH" else (food if key=="FOOD" else water)
		meters[key].label.text="%s  %d"%[key,ceili(value)]
		meters[key].bar.value=value
	inventory_label.text="BACKPACK\nFood [Q]  %d / %d\nWater [F]  %d / %d\nWood  %d / %d"%[food_stock,MAX_STOCK,water_stock,MAX_STOCK,wood_stock,wood_required]
	var prompt:=""
	if outcome=="playing":
		if feedback_time>0.0: prompt=feedback
		elif not active: prompt="Click to resume"
		else:
			var pickup:=closest_pickup("",INTERACT_RANGE)
			var camp_distance:=player_foot().distance_to(camp.global_position)
			if camp_distance<=INTERACT_RANGE and (pickup.is_empty() or camp_distance<=player_foot().distance_to(pickup.node.global_position)):
				prompt="E — light signal fire" if not fire_lit else "Signal fire lit"
				if not fire_lit and wood_stock<wood_required: prompt="Need %d more wood"%(wood_required-wood_stock)
			elif not pickup.is_empty(): prompt="E — collect %s"%pickup.kind
	prompt_label.text=prompt
	damage_overlay.color=Color(1,.15,.13,.12 if outcome=="playing" and (food<=0 or water<=0) else 0.0)
