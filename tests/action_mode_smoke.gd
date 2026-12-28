extends SceneTree
# Also copied to a standalone export; do not preload HANNES-only scripts.
var failures:=0
var checks:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func teleport(mode: Node,foot: Vector3) -> void:
	mode.player.global_position=foot+Vector3.UP*1.1
	mode.player.velocity=Vector3.ZERO
func aim(mode: Node,p: Vector3) -> void:
	mode.eyes.look_at(p,Vector3.UP)
func validate_mission(mode: Node) -> void:
	var m: Dictionary=mode.mission
	var pts: PackedVector3Array=m.positions
	check(mode.ready_ok and pts.size()<=1225 and mode.graph.get_point_count()==pts.size(),"bounded ground graph")
	check(mode.enemies.size()>=3 and mode.enemies.size()<=6 and mode.enemies.size()==m.enemies.size(),"bounded count of animated threats")
	var occupied: Dictionary={0:true}
	var reachable:=true
	for group in [m.enemies,m.ammo,m.health]:
		for i in group:
			if occupied.has(i) or mode.graph.get_point_path(0,i).is_empty(): reachable=false
			occupied[i]=true
	check(reachable and m.ammo.size()>0 and m.health.size()>0,"unique reachable encounter and usable supplies")
	check(mode.remaining==mode.enemies.size() and mode.player.enabled and mode.health==mode.MAX_HEALTH and mode.loaded==mode.MAGAZINE and mode.reserve==mode.START_RESERVE,"fresh health, ammo and enemy state")
	check(mode.weapon.get_child_count()>0 and mode.enemies[0].animation!=null and mode.enemies[0].animation.has_animation("ZombieWalk"),"embedded weapon and animated character")
	check(mode.supplies.size()==m.ammo.size()+m.health.size() and mode.outcome=="playing","pickup instances and fresh outcome")
	print("ACTION ENCOUNTER ",mode.enemies.size()," enemies, ",m.ammo.size()," ammo, ",m.health.size()," health, ",pts.size()," graph nodes")
func gameplay(mode: Node) -> void:
	var first: Dictionary=mode.enemies[0]
	var before: Vector3=first.node.position
	var initial_health: int=mode.health
	var ammo: int=mode.loaded
	mode.advance(1.0,false)
	check(first.node.position==before and mode.health==initial_health and mode.loaded==ammo,"released pointer pauses combat")
	mode.advance(.4,true)
	check(first.node.position.distance_to(before)>.01,"enemy advances toward active player")
	# Input click with visible pointer must not fire (the Walker captures it).
	mode.shot_requested=false
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	mode._input(click)
	check(not mode.shot_requested and mode.loaded==ammo,"first click does not fire")
	mode.restart()
	teleport(mode,mode.positions[0])
	# Use an actual graph edge, not mocked raycast collision.
	var adjacent: PackedInt64Array=mode.graph.get_point_connections(0)
	var point: Vector3=mode.positions[int(adjacent[0])]
	first.node.position=point
	await physics_frame
	await physics_frame
	var target:Vector3=first.node.global_position+Vector3.UP*.9
	aim(mode,target)
	var blocker:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.5,2.0,.5)
	shape.shape=box
	blocker.add_child(shape)
	mode.get_parent().add_child(blocker)
	blocker.global_position=(mode.eyes.global_position+target)*.5
	await physics_frame
	await physics_frame
	aim(mode,target)
	check(mode.shoot() and int(first.hp)==mode.ENEMY_HEALTH and mode.loaded==mode.MAGAZINE-1,"world collision blocks shot before target")
	check(not mode.shoot() and mode.loaded==mode.MAGAZINE-1,"fire rate gate")
	blocker.get_parent().remove_child(blocker)
	blocker.queue_free()
	await physics_frame
	await physics_frame
	mode.cooldown=0.0
	aim(mode,target)
	check(mode.shoot() and int(first.hp)==mode.ENEMY_HEALTH-1 and mode.loaded==mode.MAGAZINE-2,"real ray hits enemy and spends ammunition")
	mode.cooldown=0.0
	aim(mode,target)
	check(mode.shoot() and int(first.hp)==0 and not first.node.visible and first.area.collision_layer==0 and mode.remaining==mode.enemies.size()-1,"defeated enemy removed from hit targets and counter")
	mode.damage_enemy(0)
	check(mode.remaining==mode.enemies.size()-1,"elimination is idempotent")
	check(mode.begin_reload() and not mode.shoot(),"start timed reload; shooting blocked")
	var old_reserve: int=mode.reserve
	var missing: int=mode.MAGAZINE-mode.loaded
	mode.advance(.3,false)
	check(is_equal_approx(mode.reload_remaining,mode.RELOAD_TIME),"reload pauses outside captured play")
	mode.advance(mode.RELOAD_TIME+.05,true)
	check(mode.loaded==mode.MAGAZINE and mode.reserve==old_reserve-missing and mode.reload_remaining==0,"reload transfers only needed reserve")
	mode.loaded=0
	mode.reserve=0
	mode.cooldown=0
	check(not mode.shoot() and not mode.begin_reload() and mode.loaded==0,"empty weapon cannot fire or reload")
	# Supplies are collected on proximity, not on reset or paused play.
	mode.restart()
	var ammo_supply: Dictionary={}
	var med_supply: Dictionary={}
	for supply in mode.supplies:
		if supply.kind=="ammo" and ammo_supply.is_empty(): ammo_supply=supply
		if supply.kind=="health" and med_supply.is_empty(): med_supply=supply
	mode.reserve=0
	teleport(mode,ammo_supply.node.position)
	mode.advance(.01,false)
	check(ammo_supply.node.visible and mode.reserve==0,"paused pickup stays untouched")
	mode.advance(.01,true)
	check(not ammo_supply.node.visible and mode.reserve==mode.AMMO_PICKUP,"ammo pickup adds reserve")
	teleport(mode,med_supply.node.position)
	mode.health=40
	mode.advance(.01,true)
	check(not med_supply.node.visible and mode.health==75,"medkit restores health")
	mode.restart()
	check(ammo_supply.node.visible and med_supply.node.visible and first.node.visible and first.area.collision_layer==mode.TARGET_LAYER,"restart restores pickups, health and targets")
	# Force a nearby pursuer to check contact attack and cooldown.
	teleport(mode,mode.positions[0])
	first.node.position=mode.positions[0]+Vector3(.6,0,0)
	mode.advance(.01,true)
	check(mode.health==mode.MAX_HEALTH-mode.ATTACK_DAMAGE,"nearby fictional enemy causes damage")
	var damaged: int=mode.health
	mode.advance(.01,true)
	check(mode.health==damaged,"attack cooldown prevents per-frame damage")
	mode.health=1
	first.attack_cd=0.0
	mode.advance(.01,true)
	check(mode.outcome=="defeat" and not mode.player.enabled and not mode.weapon.visible,"defeat stops movement and combat")
	mode.restart()
	check(mode.outcome=="playing" and mode.health==mode.MAX_HEALTH and mode.loaded==mode.MAGAZINE and mode.remaining==mode.enemies.size(),"retry starts fresh")
	# Complete the encounter and confirm no further input can fire.
	for i in mode.enemies.size():
		for _hit in mode.ENEMY_HEALTH: mode.damage_enemy(i)
	check(mode.outcome=="victory" and mode.remaining==0 and not mode.player.enabled and not mode.shoot(),"victory ends encounter")
	mode.restart()
	check(mode.remaining==mode.enemies.size() and mode.outcome=="playing" and mode.weapon.visible,"replay restores fresh encounter")

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var scene: PackedScene=load("res://world.scn")
		var world:=scene.instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		var mode:=world.get_node("ActionMode")
		validate_mission(mode)
		check(world.find_children("*","MultiMeshInstance3D",true,false).size()>0,"portable instancing")
		await gameplay(mode)
		print("ACTION STANDALONE: %d errors / %d checks"%[failures,checks])
		quit(failures)
		return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://action-mode-test.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import actual Studio world")
	var recipe: Dictionary=load("res://scripts/vegetation_config.gd").default_recipe(app.source_world,0)
	recipe.densities.Grass=20
	recipe.spacing.Grass=1.5
	var rendering: Dictionary=load("res://scripts/vegetation_render_config.gd").defaults()
	rendering.mode="instanced"
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,{"0":recipe},rendering),"real terrain instancing available in Action")
	var world: Node3D=app.current_world
	var snapshot: PackedScene=app.snapshot
	var day: Environment=world.get_node("Environment").environment
	var home: Transform3D=world.get_node("Player").home
	check(load("res://scripts/game_rules.gd").TITLES[1]=="Action FPS" and app.game_mode==0,"new mode available without altering default")
	check(await app.select_game_mode(2),"start Action FPS")
	if not is_instance_valid(app.action):
		print("ACTION ERROR ",app.status.text)
		quit(1)
		return
	var mode: Node=app.action
	var first_mission: Dictionary=mode.mission.duplicate(true)
	check(app.current_world==world and app.snapshot==snapshot and app.game_mode==2 and world.get_node("Environment").environment==day,"Action keeps daylight Experiment snapshot unchanged")
	validate_mission(mode)
	await gameplay(mode)
	mode.loaded=1
	mode.health=50
	mode.damage_enemy(0)
	check(app.save_project(args[1]),"export independent fresh Action project")
	check(await app.select_game_mode(1) and app.game_mode==1 and not world.has_node("ActionMode"),"direct Action to Horror transition removes old gameplay")
	check(await app.select_game_mode(2) and app.game_mode==2 and not world.has_node("HorrorMode") and world.get_node("Environment").environment==day,"direct Horror to Action restores daylight")
	check(app.action.mission==first_mission and app.action.loaded==app.action.MAGAZINE,"same terrain deterministic fresh encounter")
	check(await app.select_game_mode(0) and app.game_mode==0 and app.snapshot==snapshot and not world.has_node("ActionMode") and world.get_node("Player").home==home,"Experiment spawn and editor restored")
	await process_frame
	check(not world.get_node("Player/Eyes").has_node("HeldWeapon") and app.asset_button.visible,"temporary view model removed; editor available")
	var packs: RefCounted=app.asset_library.packs
	check(packs.role("weapon","default")=="survival.pistol_1" and not packs.role("ammo","default").is_empty() and not packs.role("medkit","default").is_empty(),"semantic FPS roles have original defaults")
	var manifest:={"format":"hannes-asset-pack","version":1,"id":"action-theme","name":"Action test","author":"HANNES test","license":"MIT","notice":"Test-only mapping.","models":[],"roles":{"weapon":"survival.flare_gun","ammo":"survival.can_closed","medkit":"survival.first_aid_kit_hard","threat":"characters.zombie"}}
	check(packs.import_bytes(JSON.stringify(manifest).to_utf8_buffer(),false)=="action-theme" and packs.role("weapon","action-theme")=="survival.flare_gun","extended pack roles accepted")
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,app.vegetation_mix,app.render_settings,"action-theme"),"themed world applies")
	check(await app.select_game_mode(2) and app.action.enemy_scene!=null and app.action.weapon_mesh!=null,"themed Action mission starts")
	check(await app.select_game_mode(0),"return from themed mission")
	var tiny:={"name":"Tiny Experiment","terrain":{"width":2,"height":2,"size_x":3.0,"size_z":3.0,"height_scale":1.0,"height_offset":0.0},"samples":PackedFloat32Array([0,0,0,0]),"spawn":[.5,.5],"spawn_yaw":0,"buildings":[],"bridges":[]}
	check(await app.accept_world(tiny),"tiny Experiment still opens")
	check(not await app.select_game_mode(2) and app.game_mode==0 and is_instance_valid(app.current_world),"unsuitable world fails safely")
	DirAccess.remove_absolute(app.asset_choices.path)
	print("ACTION MODE: %d errors / %d checks"%[failures,checks])
	quit(failures)
