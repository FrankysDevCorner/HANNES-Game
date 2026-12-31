extends Node3D
## Portable fictional zombie encounter. Runtime state and UI are regenerated
## from a deterministic mission and embedded meshes in independent projects.
var world_events:RefCounted
var sequence:RefCounted
@export var mission: Dictionary={}
@export var enemy_scene: PackedScene
@export var weapon_mesh: ArrayMesh
@export var ammo_mesh: ArrayMesh
@export var health_mesh: ArrayMesh
const SIGHT_RANGE:=22.0
const WINDUP:=.5
var senses:=false
var step_timer:=0.0
const MAGAZINE:=6
const START_RESERVE:=6
const MAX_RESERVE:=24
const AMMO_PICKUP:=8
const MAX_HEALTH:=100
const HEALTH_PICKUP:=35
const ENEMY_HEALTH:=2
const ENEMY_SPEED:=2.25
const ATTACK_DAMAGE:=12
const ATTACK_INTERVAL:=1.25
const RELOAD_TIME:=1.0
const SHOT_INTERVAL:=.27
const SHOT_RANGE:=45.0
const TARGET_LAYER:=4
const WEAPON_POSITION:=Vector3(.28,-.24,-.58)
var player: CharacterBody3D
var eyes: Camera3D
var experiment_home: Transform3D
const ChaseNavigation=preload("res://scripts/chase_navigation.gd")
var graph:=AStar3D.new()
var navigation:=ChaseNavigation.new()
var positions: PackedVector3Array
var enemies: Array[Dictionary]=[]
var supplies: Array[Dictionary]=[]
var weapon: Node3D
var health_limit:=MAX_HEALTH
var initial_reserve:=START_RESERVE
var enemy_hitpoints:=ENEMY_HEALTH
var enemy_movement_speed:=ENEMY_SPEED
var contact_damage:=ATTACK_DAMAGE
var health:=MAX_HEALTH
var loaded:=MAGAZINE
var reserve:=START_RESERVE
var remaining:=0
var outcome:="playing"
var cooldown:=0.0
var reload_remaining:=0.0
var shot_requested:=false
var recoil:=0.0
var hit_timer:=0.0
var damage_timer:=0.0
var last_feedback:=""
var active:=false
var ready_ok:=false
var hud: CanvasLayer
var objective_label: Label
var direction_label: Label
var health_label: Label
var health_bar: ProgressBar
var ammo_label: Label
var ammo_hint: Label
var crosshair: Label
var feedback_label: Label
var result_label: Label
var damage_overlay: ColorRect
var hud_timer:=0.0

func _ready() -> void:
	if mission.is_empty() or enemy_scene==null or weapon_mesh==null or ammo_mesh==null or health_mesh==null: return
	if mission.get("positions",PackedVector3Array()).is_empty() or mission.get("enemies",PackedInt32Array()).is_empty(): return
	var rules: Dictionary=mission.get("rules",{})
	senses=rules.get("senses",false)==true
	health_limit=clampi(int(rules.get("player_health",MAX_HEALTH)),50,150)
	initial_reserve=clampi(int(rules.get("start_reserve",START_RESERVE)),0,24)
	enemy_hitpoints=clampi(int(rules.get("enemy_hits",ENEMY_HEALTH)),1,3)
	enemy_movement_speed=clampf(float(rules.get("enemy_speed",ENEMY_SPEED)),1.0,4.5)
	contact_damage=clampi(int(rules.get("attack_damage",ATTACK_DAMAGE)),4,25)
	player=get_parent().get_node("Player")
	eyes=player.get_node("Eyes")
	experiment_home=player.home
	positions=mission.positions
	reset_navigation()
	create_weapon()
	for i in mission.enemies: create_enemy(i)
	for i in mission.ammo: create_pickup(i,"ammo",ammo_mesh,Color("#6ecbea"))
	for i in mission.health: create_pickup(i,"health",health_mesh,Color("#8de3aa"))
	if mission.has("objectives"):
		sequence=load("res://scripts/mission_sequence.gd").new()
		sequence.setup(self,mission)
	create_hud()
	if mission.get("rules",{}).has("events"):
		world_events=load("res://scripts/world_events.gd").new()
		world_events.setup(self,"action")
	ready_ok=true
	restart()

func fitted_visual(parent: Node3D,mesh: Mesh,size: float,orientation:=false) -> MeshInstance3D:
	var visual:=MeshInstance3D.new()
	visual.mesh=mesh
	var bounds:=mesh.get_aabb()
	var longest:=maxf(.001,maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z)))
	var factor:=size/longest
	visual.scale=Vector3.ONE*factor
	if orientation and bounds.size.x>bounds.size.z and bounds.size.x>bounds.size.y:
		visual.rotation.y=PI/2
	var pivot:=bounds.get_center() if orientation else Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	visual.position=-(visual.basis*pivot)
	parent.add_child(visual)
	return visual

func create_weapon() -> void:
	weapon=Node3D.new()
	weapon.name="HeldWeapon"
	weapon.position=WEAPON_POSITION
	eyes.add_child(weapon)
	var visual:=fitted_visual(weapon,weapon_mesh,.34,true)
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func create_enemy(index: int) -> void:
	var enemy:=Node3D.new()
	enemy.name="Zombie_%02d"%(enemies.size()+1)
	add_child(enemy)
	var actor:=enemy_scene.instantiate() as Node3D
	enemy.add_child(actor)
	var animation: AnimationPlayer
	for node in actor.find_children("*","AnimationPlayer",true,false):
		animation=node
		break
	if animation!=null:
		for anim in ["ZombieIdle","ZombieWalk"]:
			if animation.has_animation(anim): animation.get_animation(anim).loop_mode=Animation.LOOP_LINEAR
	var area:=Area3D.new()
	area.name="Target"
	area.collision_layer=TARGET_LAYER
	area.collision_mask=0
	area.monitoring=false
	area.set_meta("action_enemy",enemies.size())
	enemy.add_child(area)
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.height=1.8
	capsule.radius=.43
	shape.shape=capsule
	shape.position.y=.9
	area.add_child(shape)
	enemies.append({"node":enemy,"area":area,"animation":animation,"spawn":index,"hp":enemy_hitpoints,"attack_cd":0.0,"path":PackedVector3Array(),"cursor":0,"goal":-1})

func create_pickup(index: int,kind: String,mesh: ArrayMesh,color: Color) -> void:
	var pickup:=Node3D.new()
	pickup.name=kind.capitalize()+"_%02d"%(supplies.size()+1)
	pickup.position=positions[index]
	add_child(pickup)
	var pad:=MeshInstance3D.new()
	var disc:=CylinderMesh.new()
	disc.top_radius=.38
	disc.bottom_radius=.38
	disc.height=.06
	pad.mesh=disc
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	pad.material_override=mat
	pad.position.y=.04
	pickup.add_child(pad)
	var visual:=fitted_visual(pickup,mesh,.48)
	visual.position.y+=.10
	var label:=Label3D.new()
	label.text="AMMO" if kind=="ammo" else "MEDKIT"
	label.position.y=.72
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.007
	label.font_size=32
	label.outline_size=8
	label.modulate=color
	pickup.add_child(label)
	supplies.append({"node":pickup,"kind":kind,"index":index})

func hud_label(parent: Node,text: String,size: int,color:=Color.WHITE) -> Label:
	var label:=Label.new()
	label.text=text
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	label.add_theme_color_override("font_outline_color",Color("#111b22"))
	label.add_theme_constant_override("outline_size",6)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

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
	objective_label=hud_label(objective,"",23)
	direction_label=hud_label(objective,"",16,Color("#cddce7"))
	var bottom_left:=VBoxContainer.new()
	bottom_left.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_child(bottom_left)
	bottom_left.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_left.offset_left=26
	bottom_left.offset_top=-112
	bottom_left.offset_right=260
	bottom_left.offset_bottom=-48
	health_label=hud_label(bottom_left,"",21,Color("#c0f1d0"))
	health_bar=ProgressBar.new()
	health_bar.max_value=health_limit
	health_bar.show_percentage=false
	health_bar.custom_minimum_size=Vector2(214,10)
	health_bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bottom_left.add_child(health_bar)
	var bottom_right:=VBoxContainer.new()
	bottom_right.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_child(bottom_right)
	bottom_right.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bottom_right.offset_left=-260
	bottom_right.offset_top=-126
	bottom_right.offset_right=-24
	bottom_right.offset_bottom=-48
	ammo_label=hud_label(bottom_right,"",30,Color("#d3eaf5"))
	ammo_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	ammo_hint=hud_label(bottom_right,"",16)
	ammo_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	crosshair=hud_label(content,"+",30)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.offset_left=-20
	crosshair.offset_right=20
	crosshair.offset_top=-20
	crosshair.offset_bottom=20
	crosshair.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	feedback_label=hud_label(content,"",18,Color("#bdeacb"))
	feedback_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	feedback_label.offset_left=-180
	feedback_label.offset_right=180
	feedback_label.offset_top=28
	feedback_label.offset_bottom=65
	feedback_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	result_label=hud_label(content,"",34)
	result_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	result_label.offset_left=-350
	result_label.offset_right=350
	result_label.offset_top=-65
	result_label.offset_bottom=65
	result_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var controls:=hud_label(content,"WASD  •  Shift sprint  •  Space jump  •  Click fire  •  R reload  •  T restart  •  Esc release",16)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	controls.offset_left=26
	controls.offset_top=-36
	controls.offset_right=1120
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
	step_timer=0.0
	health=health_limit
	loaded=MAGAZINE
	reserve=initial_reserve
	remaining=enemies.size()
	outcome="playing"
	cooldown=0.0
	reload_remaining=0.0
	shot_requested=false
	recoil=0.0
	hit_timer=0.0
	damage_timer=0.0
	last_feedback=""
	active=false
	var home:=experiment_home
	home.origin=positions[0]+Vector3.UP*1.1
	player.home=home
	player.enabled=true
	player.reset_player()
	weapon.show()
	weapon.position=WEAPON_POSITION
	for state in enemies:
		state.node.position=positions[int(state.spawn)]
		state.node.rotation=Vector3.ZERO
		state.node.show()
		state.area.collision_layer=TARGET_LAYER
		state.hp=enemy_hitpoints
		state.attack_cd=0.0
		state.path=PackedVector3Array()
		state.cursor=0
		state.goal=-1
		if senses: reset_senses(state)
		set_animation(state,false)
	for supply in supplies: supply.node.show()
	result_label.text=""
	update_hud()

func stop() -> void:
	if world_events!=null: world_events.restore()
	if not ready_ok: return
	ready_ok=false
	shot_requested=false
	if is_instance_valid(weapon):
		weapon.hide()
		weapon.queue_free()
	player.enabled=true
	player.home=experiment_home
	player.reset_player()

func _input(event: InputEvent) -> void:
	if ready_ok and world_events!=null and outcome=="playing" and world_events.try_device(event):
		get_viewport().set_input_as_handled()
		return
	if not ready_ok: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_T:
			restart()
			get_viewport().set_input_as_handled()
		elif event.keycode==KEY_R:
			if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: begin_reload()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and outcome=="playing":
		# The initial visible-pointer click is left to the existing Walker;
		# no accidental shot during pointer capture or UI interaction.
		shot_requested=true
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if ready_ok: advance(delta,Input.mouse_mode==Input.MOUSE_MODE_CAPTURED)

func begin_reload() -> bool:
	if outcome!="playing" or loaded>=MAGAZINE or reserve<=0 or reload_remaining>0: return false
	reload_remaining=RELOAD_TIME
	player.play_game_event("reload")
	update_hud()
	return true

func complete_reload() -> void:
	var count:=mini(MAGAZINE-loaded,reserve)
	loaded+=count
	reserve-=count
	reload_remaining=0.0

func shoot() -> bool:
	if outcome!="playing" or cooldown>0 or reload_remaining>0: return false
	if loaded<=0:
		last_feedback="Reload [R]" if reserve>0 else "Find ammo"
		hit_timer=.5
		update_hud()
		return false
	loaded-=1
	player.play_game_event("shot")
	if senses: make_noise(player.global_position-Vector3.UP,38.0)
	cooldown=SHOT_INTERVAL
	recoil=.09
	var origin:=eyes.global_position
	var query:=PhysicsRayQueryParameters3D.create(origin,origin-eyes.global_basis.z*SHOT_RANGE,1|TARGET_LAYER,[player.get_rid()])
	query.collide_with_areas=true
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	last_feedback=""
	if not hit.is_empty():
		var collider: Object=hit.collider
		if collider is Area3D and collider.has_meta("action_enemy"):
			var index:=int(collider.get_meta("action_enemy"))
			if index>=0 and index<enemies.size() and int(enemies[index].hp)>0:
				if senses: notice(enemies[index],player.global_position-Vector3.UP,false)
				damage_enemy(index)
	update_hud()
	return true

func damage_enemy(index: int) -> void:
	if index<0 or index>=enemies.size() or int(enemies[index].hp)<=0: return
	var state: Dictionary=enemies[index]
	state.hp=int(state.hp)-1
	hit_timer=.32
	last_feedback="Hit"
	if state.hp<=0:
		var audio:Node=player.event_audio()
		if audio!=null: audio.forget_enemy(state.node)
		state.node.hide()
		state.area.collision_layer=0
		set_animation(state,false)
		remaining-=1
		if world_events!=null: world_events.milestone(state.node.global_position)
		last_feedback="Cleared"
		if sequence!=null: check_sequence(0)
		elif remaining==0: finish("victory")

func check_sequence(delta:float)->void:
	if sequence==null or sequence.done() or outcome!="playing": return
	var met:bool=sequence.tick(player.global_position-Vector3.UP,delta)
	if sequence.kind=="clear": met=remaining==0
	elif sequence.kind=="kill": met=enemies[sequence.current.slot].hp<=0
	if not met: return
	sequence.advance()
	if sequence.done(): finish("victory")
	else:
		player.play_game_event("objective")
		update_hud()

func finish(result: String) -> void:
	if outcome!="playing": return
	outcome=result
	active=false
	shot_requested=false
	player.enabled=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	for state in enemies: set_animation(state,false)
	weapon.hide()
	player.play_game_event("objective" if result=="victory" else "failure")
	result_label.text=("MISSION COMPLETE\nT — play again" if sequence!=null else "AREA SECURED\nT — play again") if result=="victory" else "MISSION FAILED\nT — retry"
	update_hud()

func set_animation(state: Dictionary,moving: bool) -> void:
	var animation: AnimationPlayer=state.animation
	if animation==null: return
	var wanted:="ZombieWalk" if moving else "ZombieIdle"
	if animation.has_animation(wanted) and animation.current_animation!=wanted: animation.play(wanted,.12)

func line_clear(a: Vector3,b: Vector3) -> bool:
	var query:=PhysicsRayQueryParameters3D.create(a,b,1,[player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# Evidence belongs to one zombie. A sound fixes a position once, even if the
# player immediately turns a corner. Only new observations can move that mark.
func reset_senses(state:Dictionary)->void:
	var node:Node3D=state.node
	var index:int=state.area.get_meta("action_enemy")
	node.rotation.y=wrapf(.8+index*2.4,-PI,PI)
	state.intent="Patrolling"
	state.mark=node.position
	state.memory=0.0
	state.scan=0.0
	state.check_in=index*.021
	state.patrol=int(state.spawn)
	state.previous=-1
	state.pause=.15+.19*(index%5)
	state.turn=index
	state.swing=0.0
	state.recover=0.0
	state.stuck=0.0
	if state.animation!=null: state.animation.speed_scale=1.0

func notice(state:Dictionary,point:Vector3,seen:bool)->void:
	state.intent="Chasing" if seen else "Investigating"
	state.mark=point
	# Allow enough time to walk to a distant sound at the chosen rule speed.
	state.memory=4.0+state.node.position.distance_to(point)*1.6/enemy_movement_speed
	state.scan=0.0
	state.pause=0.0

func make_noise(point:Vector3,radius:float)->void:
	for state in enemies:
		if state.hp<=0 or state.node.position.distance_squared_to(point)>radius*radius: continue
		if state.intent!="Chasing": notice(state,point,false)
		else: state.mark=point

func sees_player(state:Dictionary,foot:Vector3)->bool:
	var node:Node3D=state.node
	var offset:=foot-node.position
	if offset.length_squared()>SIGHT_RANGE*SIGHT_RANGE: return false
	# Nearby movement is noticeable even from behind. Solid cover still works.
	if offset.length_squared()>2.4*2.4:
		offset.y=0
		if node.basis.z.dot(offset.normalized())<.5: return false
	return line_clear(node.global_position+Vector3.UP*1.48,player.global_position+Vector3.UP*.38)

func listen_and_look(foot:Vector3,delta:float)->void:
	step_timer=maxf(0.0,step_timer-delta)
	var speed:=Vector2(player.get_real_velocity().x,player.get_real_velocity().z).length()
	if step_timer<=0.0 and player.is_on_floor() and speed>.6:
		var sprint:=speed>5.5
		make_noise(foot,13.0 if sprint else 5.0)
		step_timer=.28 if sprint else .45
	var focus:=Vector3.ZERO
	var priority:=0
	for state in enemies:
		if state.hp<=0: continue
		state.spotted=false
		state.check_in-=delta
		if state.check_in<=0.0:
			state.check_in=.18
			if sees_player(state,foot):
				state.spotted=state.intent!="Chasing"
				notice(state,foot,true)
			elif state.intent=="Chasing": state.intent="Tracking"
		if state.intent in ["Patrolling","Searching"]: continue
		state.memory-=delta
		var distance:float=state.node.position.distance_to(state.mark)
		if state.intent!="Chasing" and (state.memory<=0 or distance<.85 or state.stuck>2.0):
			state.intent="Searching"
			state.scan=3.4
			state.heading=state.node.rotation.y
			state.stuck=0.0
			continue
		var rank:=2 if state.intent=="Chasing" else 1
		if rank>priority:
			priority=rank
			focus=state.mark
	# Share the terrain probe budget. Other agents follow their own marks on
	# the discovered graph. Wandering alone never expands it.
	if priority>0: navigation.advance(focus,delta)

func patrol_goal(state:Dictionary,delta:float)->int:
	state.pause=maxf(0.0,state.pause-delta)
	if state.pause>0: return -1
	var node:Node3D=state.node
	if state.patrol>=0 and node.position.distance_to(graph.get_point_position(state.patrol))<.16:
		state.pause=.65+.23*(state.turn%5)
		state.patrol=-1
		return -1
	if state.patrol<0 or state.stuck>1.5:
		var here:=navigation.closest(node.position)
		var adjacent:=graph.get_point_connections(here)
		var best:=-INF
		var home:Vector3=positions[state.spawn]
		state.turn+=1
		state.stuck=0.0
		state.patrol=here
		for i in adjacent.size():
			var id:=int(adjacent[(i+state.turn)%adjacent.size()])
			var d:=graph.get_point_position(id).distance_to(home)
			var score:=-maxf(0.0,d-7.5)
			if id==state.previous: score-=2.0
			if score>best:
				best=score
				state.patrol=id
		state.previous=here
	return state.patrol

func reset_path(state:Dictionary)->void:
	state.path=PackedVector3Array()
	state.goal=-1
	state.cursor=0

func follow_clue(state:Dictionary,delta:float)->void:
	var node:Node3D=state.node
	if state.intent=="Searching":
		state.scan-=delta
		node.rotation.y=state.heading+sin((3.4-state.scan)*TAU/3.4)*1.8
		set_animation(state,false)
		if state.scan<=0:
			state.intent="Patrolling"
			state.patrol=-1
			state.previous=-1
			reset_path(state)
		return
	var before:=node.position
	var patrol:bool=state.intent=="Patrolling"
	var goal:=patrol_goal(state,delta) if patrol else navigation.closest(state.mark)
	if goal<0:
		set_animation(state,false)
		return
	var destination:Vector3=graph.get_point_position(goal) if patrol else state.mark
	var pace:=.43 if patrol else (1.0 if state.intent=="Chasing" else .85)
	move_enemy(state,delta,goal,destination,pace)
	if before.is_equal_approx(node.position): state.stuck+=delta
	else: state.stuck=0.0

func can_strike(node:Node3D,foot:Vector3)->bool:
	return node.position.distance_to(foot)<=1.4 and line_clear(node.global_position+Vector3.UP*.9,player.global_position)

func take_hit(state:Dictionary)->void:
	health=maxi(0,health-contact_damage)
	damage_timer=.35
	state.attack_cd=ATTACK_INTERVAL
	if health<=0: finish("defeat")

func act_on_clue(state:Dictionary,delta:float,foot:Vector3)->void:
	var node:Node3D=state.node
	if state.swing>0:
		state.swing=maxf(0,state.swing-delta)
		if state.swing==0:
			# Commit to the direction at wind-up. Check reach and cover again
			# at the extension of the hands, so a sidestep or retreat works.
			var offset:=foot-node.position
			offset.y=0
			state.recover=.28
			state.attack_cd=ATTACK_INTERVAL
			if (offset.length_squared()<.01 or node.basis.z.dot(offset.normalized())>.55) and can_strike(node,foot):
				take_hit(state)
		return
	if state.recover>0:
		state.recover=maxf(0,state.recover-delta)
		return
	if state.attack_cd<=0 and can_strike(node,foot):
		var offset:=foot-node.position
		node.rotation.y=atan2(offset.x,offset.z)
		state.swing=WINDUP
		var clip:AnimationPlayer=state.animation
		if clip!=null and clip.has_animation("ZombieAttack"):
			clip.play("ZombieAttack",.08,.65/WINDUP)
			clip.seek(.55,true)
		return
	follow_clue(state,delta)

func move_enemy(state: Dictionary,delta: float,goal: int,foot: Vector3,pace:=1.0) -> void:
	var node: Node3D=state.node
	var distance:=node.position.distance_to(foot)
	var stride:=enemy_movement_speed*pace*delta
	if (not senses and distance<1.12) or (senses and state.intent=="Chasing" and distance<1.12 and can_strike(node,foot)):
		set_animation(state,false)
		return
	var target: Vector3
	if distance<=3.0 and absf(foot.y-node.position.y)<.8 and line_clear(node.global_position+Vector3.UP*.9,foot+Vector3.UP) and navigation.safe_step(node.position,node.position.move_toward(foot,stride)):
		target=foot
		state.path=PackedVector3Array()
		state.cursor=0
	else:
		var path: PackedVector3Array=state.path
		var cursor:=int(state.cursor)
		var at_waypoint:=cursor>0 and cursor<=path.size() and node.position.distance_to(path[cursor-1])<.13
		if path.is_empty() or (cursor>=path.size() and int(state.goal)!=goal) or (int(state.goal)!=goal and at_waypoint):
			var from:=navigation.closest(node.position)
			path=graph.get_point_path(from,goal)
			cursor=0
			if path.size()>1 and node.position.distance_to(path[0])<.15: cursor=1
			state.path=path
			state.cursor=cursor
			state.goal=goal
		if cursor>=path.size():
			set_animation(state,false)
			return
		target=path[cursor]
		if node.position.distance_to(target)<.09:
			node.position=target
			state.cursor=cursor+1
			set_animation(state,false)
			return
	var diff:=target-node.position
	var flat:=Vector3(diff.x,0,diff.z)
	if flat.length_squared()>.001:
		var heading:=atan2(flat.x,flat.z)
		node.rotation.y=rotate_toward(node.rotation.y,heading,delta*5.0) if senses else heading
	var next:=node.position.move_toward(target,stride)
	# Avoid pushing through each other in narrow passages. No physics bodies
	# or dynamic navigation rebuilds are necessary for the bounded encounter.
	for other in enemies:
		if other.node==node or int(other.hp)<=0: continue
		var other_pos: Vector3=other.node.position
		if next.distance_to(other_pos)<.56 and next.distance_to(other_pos)<node.position.distance_to(other_pos):
			set_animation(state,false)
			return
	node.position=next
	set_animation(state,true)

func advance(delta: float,is_active: bool) -> void:
	if not ready_ok or outcome!="playing": return
	var was_active:=active
	active=is_active
	if not active:
		if world_events!=null: world_events.pause_devices()
		shot_requested=false
		for state in enemies:
			if senses and state.animation!=null: state.animation.speed_scale=0.0
			else: set_animation(state,false)
		if was_active:
			player.stop_enemy_audio()
			update_hud()
		return
	if world_events!=null: world_events.tick(delta)
	cooldown=maxf(0.0,cooldown-delta)
	hit_timer=maxf(0.0,hit_timer-delta)
	damage_timer=maxf(0.0,damage_timer-delta)
	recoil=maxf(0.0,recoil-delta*.55)
	weapon.position=WEAPON_POSITION+Vector3(0,0,recoil)
	if reload_remaining>0:
		reload_remaining=maxf(0.0,reload_remaining-delta)
		if reload_remaining<=0: complete_reload()
	if shot_requested:
		shot_requested=false
		shoot()
		if outcome!="playing": return
	var foot:=player.global_position-Vector3.UP*1.0
	# Pickups stay available until useful, and are collected only during play.
	for supply in supplies:
		var pickup: Node3D=supply.node
		if not pickup.visible or pickup.position.distance_to(foot)>1.3: continue
		if supply.kind=="ammo" and reserve<MAX_RESERVE:
			reserve=mini(MAX_RESERVE,reserve+AMMO_PICKUP)
			pickup.hide()
			player.play_game_event("pickup")
		elif supply.kind=="health" and health<health_limit:
			health=mini(health_limit,health+HEALTH_PICKUP)
			pickup.hide()
			player.play_game_event("pickup")
	check_sequence(delta)
	if outcome!="playing": return
	var goal:=-1
	if senses: listen_and_look(foot,delta)
	else: goal=navigation.advance(foot,delta)
	var audio:Node=player.event_audio()
	if audio!=null: audio.begin_enemy_frame(delta)
	for state in enemies:
		if int(state.hp)<=0: continue
		state.attack_cd=maxf(0.0,float(state.attack_cd)-delta)
		var node:Node3D=state.node
		var before:=node.global_position
		var swinging:bool=senses and state.swing>0
		if senses:
			if not was_active and state.animation!=null: state.animation.speed_scale=1.0
			act_on_clue(state,delta,foot)
		else:
			move_enemy(state,delta,goal,foot)
			if state.attack_cd<=0 and can_strike(node,foot): take_hit(state)
		if outcome!="playing": return
		if audio!=null:
			var alert:bool=senses and state.spotted
			var windup:bool=senses and not swinging and state.swing>0
			audio.tick_enemy(node,player,delta,before.distance_to(node.global_position),alert,windup)
	hud_timer+=delta
	if not was_active or hud_timer>=.06:
		hud_timer=0.0
		update_hud()

func update_hud() -> void:
	if not is_instance_valid(objective_label): return
	objective_label.text="CLEAR THE AREA  ·  %d / %d remaining"%[remaining,enemies.size()]
	var status:=""
	var closest:=Vector3.ZERO
	var distance:=INF
	for state in enemies:
		if int(state.hp)<=0: continue
		var offset: Vector3=state.node.position-player.global_position
		var d:=offset.length()
		if d<distance:
			distance=d
			closest=offset
			if senses: status="Dodge!" if state.swing>0 else str(state.intent)
	if remaining>0:
		var local:=player.global_basis.inverse()*Vector3(closest.x,0,closest.z).normalized()
		var arrow:="↑" if local.z<-.6 else ("↓" if local.z>.6 else ("→" if local.x>0 else "←"))
		direction_label.text="Nearest threat %s  ·  %d m"%[arrow,roundi(distance)]
		if senses:
			direction_label.text+="  ·  "+status
			direction_label.modulate=Color("#ff9e7a") if status=="Dodge!" else Color.WHITE
	else: direction_label.text="All clear"
	if sequence!=null:
		objective_label.text=sequence.heading()
		if not sequence.done():
			var hint:String=sequence.hint(player)
			if sequence.kind=="kill": hint=sequence.guide_to(player,enemies[sequence.current.slot].node.global_position)
			if sequence.kind=="clear": hint="%d remaining"%remaining
			if not hint.is_empty(): objective_label.text+="  ·  "+hint
	if not active and outcome=="playing": direction_label.text+="  ·  Click to resume"
	health_label.text="HEALTH  %d"%health
	health_bar.value=health
	ammo_label.text="%02d / %02d"%[loaded,reserve]
	ammo_hint.text="RELOADING…" if reload_remaining>0 else ("RELOAD [R]" if loaded==0 and reserve>0 else ("FIND AMMO" if loaded==0 else "AMMO"))
	feedback_label.text=last_feedback if hit_timer>0 and outcome=="playing" else ""
	crosshair.modulate=Color("#9af2b9") if hit_timer>0 and last_feedback in ["Hit","Cleared"] else Color.WHITE
	crosshair.visible=outcome=="playing"
	damage_overlay.color=Color(1,.12,.08,damage_timer*.38 if outcome=="playing" else 0.0)
