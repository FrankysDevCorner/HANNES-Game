extends SceneTree
# Also copied into the exported project; no HANNES dependencies on standalone branch.
var errors:=0
var checks:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func teleport(h: Node,p: Vector3) -> void:
	h.player.global_position=p+Vector3.UP*1.1
	h.player.velocity=Vector3.ZERO
func validate_mission(h: Node) -> void:
	var m: Dictionary=h.mission
	var pts: PackedVector3Array=m.positions
	var route: PackedInt32Array=m.route
	check(h.ready_ok and h.graph.get_point_count()==pts.size() and pts.size()<=1225,"bounded connected mission graph")
	check(route.size()>=7 and route[0]==0 and route[-1]==m.relay,"reachable relay route")
	var linked:=true
	for i in range(1,route.size()): linked=linked and h.graph.are_points_connected(route[i-1],route[i])
	check(linked and not h.graph.get_point_path(0,m.relay).is_empty(),"route graph actually connected")
	var pickups:=true
	for idx in m.batteries: pickups=pickups and route.has(idx) and idx!=0 and idx!=m.relay
	check(pickups and m.batteries.size()>=2,"batteries along reachable path")
	check(pts[m.enemy].distance_to(pts[0])>=4.0,"enemy distant from spawn")
	check(h.environment_node.environment.background_mode==Environment.BG_SKY and h.environment_node.environment.sky==h.night_sky and h.night_sky!=null and h.sun.light_energy<.1 and h.torch.visible,"embedded dark sky, night environment and real flashlight")
	check(h.enemy.get_child_count()>0 and h.animation!=null and h.animation.has_animation("ZombieWalk"),"real animated asset")
	check(h.outcome=="playing" and not h.relay_active and is_equal_approx(h.charge,h.START_CHARGE),"fresh mission")
	print("HORROR MISSION graph ",pts.size()," nodes / ",int(m.edges.size()/2)," links; relay ",route.size()-1," steps, ",pts[0].distance_to(pts[m.relay]),"m; ",m.batteries.size()," batteries")
func gameplay(h: Node) -> void:
	var initial: float=h.charge
	var enemy_pos: Vector3=h.enemy.position
	h.advance(1.0,false)
	check(is_equal_approx(h.charge,initial) and h.enemy.position==enemy_pos,"released pointer pauses mission")
	h.advance(1.0,true)
	check(is_equal_approx(h.charge,initial-1) and h.enemy.position==enemy_pos,"flashlight drains, enemy stays still")
	h.toggle_light()
	h.advance(.4,true)
	check(not h.light_on and h.enemy.position.distance_to(enemy_pos)>.01 and is_equal_approx(h.charge,initial-1),"enemy pursues only in darkness")
	h.toggle_light()
	h.charge=.1
	h.advance(.2,true)
	check(not h.light_on and is_zero_approx(h.charge) and not h.torch.visible,"depletion extinguishes flashlight")
	teleport(h,h.positions[h.mission.batteries[0]])
	h.advance(.01,true)
	check(h.charge>0.0 and not h.batteries[0].visible,"battery pickup restores charge")
	h.toggle_light()
	check(h.light_on and h.torch.visible,"recharged flashlight works")
	h.restart()
	check(h.batteries[0].visible and h.enemy.position==h.positions[h.mission.enemy] and h.player.enabled,"restart restores pickups, enemy and player")
	h.interact()
	check(not h.relay_active and h.outcome=="playing","extraction locked before relay")
	teleport(h,h.positions[h.mission.relay])
	h.interact()
	check(h.relay_active and h.outcome=="playing","relay activates nearby")
	h.interact()
	check(h.outcome=="playing","cannot escape at relay")
	teleport(h,h.positions[0])
	h.interact()
	check(h.outcome=="escaped" and not h.player.enabled,"escape at extraction")
	h.restart()
	h.toggle_light()
	h.enemy.position=h.player.global_position-Vector3.UP
	h.advance(.01,true)
	check(h.outcome=="caught" and not h.player.enabled,"darkness capture causes loss")
	h.restart()
	check(h.outcome=="playing" and h.player.enabled and not h.relay_active,"loss restarts cleanly")
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var scene: PackedScene=load("res://world.scn")
		var world:=scene.instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		var h:=world.get_node("HorrorMode")
		validate_mission(h)
		check(world.find_children("*","MultiMeshInstance3D",true,false).size()>0,"independent export retains R23 vegetation")
		gameplay(h)
		print("HORROR STANDALONE: %d errors / %d checks"%[errors,checks])
		quit(errors)
		return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://horror-mode-test.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import actual Studio world")
	check(app.game_mode==0 and load("res://scripts/game_rules.gd").TITLES[0]=="Survival Horror","Experiment remains default")
	# Exercise the exact R23 rendering/export combination, not just baked terrain.
	var config=load("res://scripts/vegetation_config.gd")
	var rendering=load("res://scripts/vegetation_render_config.gd").defaults()
	rendering.mode="instanced"
	var recipe: Dictionary=config.default_recipe(app.source_world,0)
	recipe.densities.Grass=20
	recipe.spacing.Grass=1.5
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,{"0":recipe},rendering),"R23 vegetation remains configurable before gameplay")
	check(app.current_world.find_children("*","MultiMeshInstance3D",true,false).size()>0,"real instanced vegetation in mode export")
	var world: Node3D=app.current_world
	var day:Environment=world.get_node("Environment").environment
	var sun_energy:float=world.get_node("Sun").light_energy
	var snapshot: PackedScene=app.snapshot
	var initial_home: Transform3D=world.get_node("Player").home
	check(await app.select_game_mode(1),"start horror mode")
	if not is_instance_valid(app.horror): print("MODE ERROR ",app.status.text);quit(1);return
	var h: Node=app.horror
	var first_mission: Dictionary=h.mission.duplicate(true)
	check(app.current_world==world and app.snapshot==snapshot and app.game_mode==1,"mode does not rebuild or overwrite Experiment")
	check(not app.asset_button.visible,"editor not active during mission")
	validate_mission(h)
	gameplay(h)
	teleport(h,h.positions[h.mission.relay])
	h.interact()
	check(h.relay_active and app.save_project(args[1]),"export in-progress horror resets to initial mission")
	var clean:=snapshot.instantiate()
	check(not clean.has_node("HorrorMode") and clean.get_node("Environment").environment.background_mode==Environment.BG_SKY,"Experiment snapshot never mutated")
	clean.free()
	check(await app.select_game_mode(0),"return to Experiment")
	check(app.current_world==world and app.current_world.get_node("Environment").environment==day and is_equal_approx(app.current_world.get_node("Sun").light_energy,sun_energy),"daylight restored")
	check(not world.has_node("HorrorMode") and app.asset_button.visible and app.snapshot==snapshot and world.get_node("Player").home==initial_home,"existing editor, spawn and world remain")
	app.open_asset_panel()
	check(is_instance_valid(app.asset_panel) and not app.rules_button.visible,"Experiment editor still works")
	app.close_asset_panel()
	check(app.rules_button.visible,"mode selector returns")
	check(await app.select_game_mode(1),"re-enter mode")
	check(app.horror.outcome=="playing" and not app.horror.relay_active,"new mission starts clean")
	# Same plan on identical terrain; switching back and forth never rerolls.
	check(app.horror.mission==first_mission,"mission deterministic on unchanged world")
	check(await app.select_game_mode(0),"return after replay")
	# Tiny unsupported world should decline safely rather than replace Experiment.
	# Synthetic small terrain keeps this test independent of PCK-excluded fixtures.
	var tiny := {"name":"Tiny Experiment","terrain":{"width":2,"height":2,"size_x":3.0,"size_z":3.0,"height_scale":1.0,"height_offset":0.0},"samples":PackedFloat32Array([0,0,0,0]),"spawn":[.5,.5],"spawn_yaw":0,"buildings":[],"bridges":[]}
	check(await app.accept_world(tiny),"tiny Experiment world remains playable")
	check(not await app.select_game_mode(1) and app.game_mode==0 and is_instance_valid(app.current_world),"unsuitable world fails safely")
	print("HORROR MODE: %d errors / %d checks"%[errors,checks])
	quit(errors)
