extends SceneTree
# Also copied unchanged into the independent exported project.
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
func supplies(mode: Node,kind: String) -> Array:
	return mode.pickups.filter(func(p): return p.kind==kind)
func collect(mode: Node,pickup: Dictionary) -> bool:
	teleport(mode,pickup.node.global_position)
	return mode.interact()
func verify_mission(mode: Node) -> void:
	var m: Dictionary=mode.mission
	var pts: PackedVector3Array=m.positions
	check(mode.ready_ok and pts.size()>12 and pts.size()<=1225,"bounded valid ground graph")
	var graph:=AStar3D.new()
	for i in pts.size(): graph.add_point(i,pts[i])
	var edges: PackedInt32Array=m.edges
	for i in range(0,edges.size(),2):
		if not graph.are_points_connected(edges[i],edges[i+1]): graph.connect_points(edges[i],edges[i+1])
	var used: Dictionary={0:true}
	var reachable:=true
	for group in [[m.camp],m.wood,m.food,m.water]:
		for i in group:
			if used.has(i) or graph.get_point_path(0,i).is_empty(): reachable=false
			used[i]=true
	check(reachable and used.size()==13,"all camp and supplies distinct and reachable")
	check(m.wood.size()==3 and m.food.size()==4 and m.water.size()==4 and mode.pickups.size()==11,"three wood, four food, four water")
	check(mode.camp_unlit.visible and not mode.camp_lit.visible and not mode.camp_light.visible and not mode.fire_lit,"unlit camp uses embedded visual")
	check(mode.food_mesh.get_surface_count()>0 and mode.water_mesh.get_surface_count()>0 and mode.wood_mesh.get_surface_count()>0 and mode.camp_mesh.get_surface_count()>0 and mode.fire_mesh.get_surface_count()>0,"all five actual meshes embedded")
	check(mode.player.enabled and mode.outcome=="playing" and mode.health==mode.MAX_HEALTH and mode.food==mode.START_FOOD and mode.water==mode.START_WATER and mode.elapsed==0.0,"fresh expedition balances")
	print("SURVIVAL EXPEDITION ",pts.size()," graph nodes; ",mode.pickups.size()," supplies; camp index ",m.camp)
func gameplay(mode: Node) -> void:
	var food: Array=supplies(mode,"food")
	var water: Array=supplies(mode,"water")
	var wood: Array=supplies(mode,"wood")
	mode.pending.append("eat")
	mode.advance(2.0,false)
	check(mode.elapsed==0.0 and mode.food==mode.START_FOOD and mode.water==mode.START_WATER and mode.pending.is_empty(),"released pointer pauses clock, drains and queued actions")
	mode.advance(1.0,true)
	check(is_equal_approx(mode.elapsed,1.0) and is_equal_approx(mode.food,mode.START_FOOD-mode.FOOD_DRAIN) and is_equal_approx(mode.water,mode.START_WATER-mode.WATER_DRAIN),"active time drains food and water")
	check(not mode.use_food() and not mode.use_water() and mode.food_stock==0 and mode.water_stock==0,"cannot consume missing supplies")
	teleport(mode,mode.positions[0])
	check(not mode.interact() and mode.food_stock==0 and mode.water_stock==0 and mode.wood_stock==0,"no remote collection")
	teleport(mode,food[0].node.global_position)
	mode.advance(.1,true)
	check(food[0].node.visible and mode.food_stock==0,"supplies require interaction")
	mode.pending.append("interact")
	mode.advance(.01,true)
	check(not food[0].node.visible and mode.food_stock==1,"queued E collects nearby food")
	check(not mode.interact() and mode.food_stock==1,"collected supply cannot be collected twice")
	check(collect(mode,food[1]) and collect(mode,food[2]) and mode.food_stock==mode.MAX_STOCK,"backpack stores three units")
	check(not collect(mode,food[3]) and food[3].node.visible,"full backpack leaves supply on ground")
	mode.food=100.0
	check(not mode.use_food() and mode.food_stock==mode.MAX_STOCK,"cannot waste food at full meter")
	mode.food=40.0
	check(mode.use_food() and mode.food==75.0 and mode.food_stock==2,"eat restores meter from backpack")
	check(collect(mode,food[3]) and mode.food_stock==3,"free slot can collect remaining food")
	check(collect(mode,water[0]) and mode.water_stock==1 and not water[0].node.visible,"collect water")
	mode.water=68.0
	check(mode.use_water() and mode.water==100.0 and mode.water_stock==0,"drink capped at full meter")
	teleport(mode,mode.camp.global_position)
	check(not mode.interact() and not mode.fire_lit,"cannot light signal fire without wood")
	for pickup in wood:
		check(collect(mode,pickup),"collect distinct wood")
	check(mode.wood_stock==mode.WOOD_REQUIRED and wood.all(func(p): return not p.node.visible),"wood objective complete")
	teleport(mode,mode.camp.global_position)
	check(mode.interact() and mode.fire_lit and mode.wood_stock==0 and mode.camp_lit.visible and mode.camp_light.visible and not mode.camp_unlit.visible,"ignite correct embedded camp visual and consume wood")
	check(not mode.interact() and mode.fire_lit and mode.outcome=="playing","fire alone not victory")
	mode.health=50.0
	mode.food=80.0
	mode.water=80.0
	mode.advance(1.0,true)
	check(is_equal_approx(mode.health,51.4),"lit camp restores health when supplied")
	mode.restart()
	check(mode.player.enabled and mode.outcome=="playing" and mode.elapsed==0 and not mode.fire_lit and mode.wood_stock==0 and mode.food_stock==0 and mode.water_stock==0 and mode.pickups.all(func(p): return p.node.visible),"restart restores camp, backpack and all supplies")
	mode.health=30.0
	mode.food=0.0
	mode.water=0.0
	mode.advance(1.0,false)
	check(mode.health==30.0,"no paused starvation damage")
	mode.advance(1.0,true)
	check(mode.health==18.0,"empty meters damage health")
	mode.advance(2.0,true)
	check(mode.outcome=="defeat" and not mode.player.enabled and mode.health==0.0,"defeat disables movement")
	mode.restart()
	mode.elapsed=mode.DURATION-1.0
	mode.food=100.0
	mode.water=100.0
	mode.advance(1.0,true)
	check(mode.outcome=="playing" and not mode.fire_lit and mode.elapsed>=mode.DURATION,"clock alone not victory")
	for pickup in wood: collect(mode,pickup)
	teleport(mode,mode.camp.global_position)
	check(mode.interact() and mode.outcome=="victory" and not mode.player.enabled,"late ignition completes elapsed objective")
	mode.restart()
	# A complete viable expedition, simulated at one-second game ticks.
	for i in 3:
		collect(mode,food[i])
		collect(mode,water[i])
	for pickup in wood: collect(mode,pickup)
	teleport(mode,mode.camp.global_position)
	mode.interact()
	for tick in int(mode.DURATION):
		if mode.food<55.0: mode.use_food()
		if mode.water<55.0: mode.use_water()
		mode.advance(1.0,true)
	check(mode.outcome=="victory" and mode.health>95.0 and mode.elapsed>=mode.DURATION and mode.fire_lit,"complete balanced 120-second expedition can win without starvation")
	check(not mode.player.enabled and mode.result_label.text.contains("RESCUE"),"victory displays result and stops movement")
	mode.restart()
	check(mode.health==mode.MAX_HEALTH and mode.food==mode.START_FOOD and mode.water==mode.START_WATER and mode.outcome=="playing" and mode.player.enabled and not mode.fire_lit,"retry is fresh")
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var scene: PackedScene=load("res://world.scn")
		var world:=scene.instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		var mode:=world.get_node("SurvivalMode")
		verify_mission(mode)
		check(world.find_children("*","MultiMeshInstance3D",true,false).size()>0,"portable vegetation instancing")
		gameplay(mode)
		print("SURVIVAL STANDALONE: %d errors / %d checks"%[failures,checks])
		quit(failures)
		return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://survival-mode-test.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import actual Studio world")
	var recipe: Dictionary=load("res://scripts/vegetation_config.gd").default_recipe(app.source_world,0)
	recipe.densities.Grass=20
	recipe.spacing.Grass=1.5
	var rendering: Dictionary=load("res://scripts/vegetation_render_config.gd").defaults()
	rendering.mode="instanced"
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,{"0":recipe},rendering),"real terrain instancing available")
	var world: Node3D=app.current_world
	var snapshot: PackedScene=app.snapshot
	var day: Environment=world.get_node("Environment").environment
	var home: Transform3D=world.get_node("Player").home
	check(load("res://scripts/game_rules.gd").TITLES[2]=="Survival" and app.game_mode==0,"fourth game mode without modifying default")
	check(await app.select_game_mode(3),"start Survival")
	if not is_instance_valid(app.survival):
		print("SURVIVAL ERROR ",app.status.text)
		quit(1)
		return
	var mode: Node=app.survival
	var first_mission: Dictionary=mode.mission.duplicate(true)
	check(app.current_world==world and app.snapshot==snapshot and app.game_mode==3 and world.get_node("Environment").environment==day,"survival uses unchanged Experiment world and daylight")
	verify_mission(mode)
	gameplay(mode)
	mode.food=37.0
	mode.water=25.0
	mode.elapsed=30.0
	collect(mode,supplies(mode,"wood")[0])
	check(app.save_project(args[1]),"export independent fresh survival project")
	check(await app.select_game_mode(2) and app.game_mode==2 and not world.has_node("SurvivalMode"),"Survival to Action transition removes former gameplay")
	check(await app.select_game_mode(1) and app.game_mode==1 and not world.has_node("ActionMode"),"Action to Horror transition retained")
	check(await app.select_game_mode(3) and app.game_mode==3 and not world.has_node("HorrorMode") and world.get_node("Environment").environment==day,"Horror to Survival restores daylight")
	check(app.survival.mission==first_mission and app.survival.elapsed==0.0,"same world deterministic fresh mission")
	check(await app.select_game_mode(0) and app.game_mode==0 and app.snapshot==snapshot and not world.has_node("SurvivalMode") and world.get_node("Player").home==home and app.asset_button.visible,"Experiment restores original spawn and editor")
	var packs: RefCounted=app.asset_library.packs
	check(packs.role("food","default")=="survival.can_closed" and packs.role("water","default")=="survival.water_bottle_1" and packs.role("wood","default")=="survival.wood_log" and packs.role("camp","default")=="survival.bonfire" and packs.role("campfire","default")=="survival.bonfire_fire","new semantic survival roles")
	var manifest:={"format":"hannes-asset-pack","version":1,"id":"survival-theme","name":"Survival test","author":"HANNES test","license":"MIT","notice":"Test-only mapping.","models":[],"roles":{"food":"survival.can_red","water":"survival.water_bottle_2","wood":"survival.wood_log","camp":"survival.tent","campfire":"survival.bonfire_fire","relay":"survival.radio","weapon":"survival.flare_gun"}}
	check(packs.import_bytes(JSON.stringify(manifest).to_utf8_buffer(),false)=="survival-theme" and packs.role("food","survival-theme")=="survival.can_red","extended pack roles accepted alongside prior modes")
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,app.vegetation_mix,app.render_settings,"survival-theme"),"themed world applies")
	check(await app.select_game_mode(3) and app.survival.food_mesh!=null and app.survival.camp_mesh!=null,"themed survival starts")
	check(await app.select_game_mode(0),"return from themed expedition")
	var tiny:={"name":"Tiny Experiment","terrain":{"width":2,"height":2,"size_x":3.0,"size_z":3.0,"height_scale":1.0,"height_offset":0.0},"samples":PackedFloat32Array([0,0,0,0]),"spawn":[.5,.5],"spawn_yaw":0,"buildings":[],"bridges":[]}
	check(await app.accept_world(tiny),"tiny Experiment still opens")
	check(not await app.select_game_mode(3) and app.game_mode==0 and is_instance_valid(app.current_world),"unsuitable world fails safely")
	DirAccess.remove_absolute(app.asset_choices.path)
	print("SURVIVAL MODE: %d errors / %d checks"%[failures,checks])
	quit(failures)
