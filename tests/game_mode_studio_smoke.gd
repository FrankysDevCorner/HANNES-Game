extends SceneTree
# Runs against the real Game app or any exported customized mode, without
# preloading editor-only scripts in the independent project.
var failures:=0
var checks:=0
const IDS:=["horror","action","survival","exploration"]
const CUSTOM:={"horror":{"start_charge":15.0,"pickup_charge":12.0,"battery_count":2,"enemy_speed":2.2,"relay_distance":25.0},"action":{"enemy_limit":4,"enemy_hits":3,"enemy_speed":3.0,"player_health":140,"attack_damage":20,"start_reserve":18},"survival":{"duration":180.0,"food_drain":1.4,"water_drain":1.75,"wood_required":5},"exploration":{"station_count":6,"survey_spread":1.2,"guidance":false},"ridge":{"uplink_count":3,"drone_count":2,"charge_cost":1,"emp_seconds":7,"drone_speed":2.5}}
func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func teleport(mode: Node,foot: Vector3) -> void:
	mode.player.global_position=foot+Vector3.UP*1.1
	mode.player.velocity=Vector3.ZERO
func verify_horror(mode: Node) -> void:
	check(mode.mission.rules==CUSTOM.horror and mode.ready_ok,"horror mission includes custom rules")
	check(mode.charge==15.0 and mode.initial_charge==15.0 and mode.battery_gain==12.0 and is_equal_approx(mode.threat_speed,2.2),"custom flashlight and pursuit parameters")
	check(mode.batteries.size()==2 and mode.mission.batteries.size()==2,"custom battery placement count")
	mode.advance(1.0,true)
	check(is_equal_approx(mode.charge,14.0),"configured charge actually drains")
	teleport(mode,mode.positions[mode.mission.batteries[0]])
	mode.advance(.1,true)
	check(not mode.batteries[0].visible and is_equal_approx(mode.charge,25.9),"configured pickup restores custom amount")
	mode.restart()
	check(mode.charge==15.0 and mode.batteries[0].visible,"restart retains custom values")
func verify_action(mode: Node) -> void:
	check(mode.mission.rules==CUSTOM.action and mode.ready_ok,"action mission includes custom rules")
	check(mode.enemies.size()==4 and mode.remaining==4,"custom enemy limit placed on fixture")
	check(mode.health==140 and mode.health_bar.max_value==140 and mode.reserve==18 and mode.contact_damage==20 and mode.enemy_movement_speed==3.0,"custom starting combat state and HUD")
	check(mode.enemies[0].hp==3 and mode.enemy_hitpoints==3,"custom enemy health")
	mode.damage_enemy(0)
	mode.damage_enemy(0)
	check(mode.enemies[0].hp==1 and mode.remaining==4,"two hits do not eliminate custom enemy")
	mode.damage_enemy(0)
	check(mode.enemies[0].hp==0 and mode.remaining==3,"third hit eliminates exactly one")
	mode.restart()
	teleport(mode,mode.positions[0])
	mode.enemies[0].node.position=mode.positions[0]+Vector3(.6,0,0)
	mode.advance(.01,true)
	check(mode.health==120,"custom contact damage actually applied")
	mode.restart()
	check(mode.health==140 and mode.reserve==18 and mode.remaining==4 and mode.enemies[0].hp==3,"restart retains personalized action state")
func verify_survival(mode: Node) -> void:
	check(mode.mission.rules==CUSTOM.survival and mode.ready_ok,"survival mission includes rules")
	check(mode.duration==180.0 and mode.wood_required==5 and is_equal_approx(mode.food_rate,1.4) and is_equal_approx(mode.water_rate,1.75),"custom duration, resources and drains")
	check(mode.mission.wood.size()==5 and mode.mission.food.size()>=7 and mode.mission.water.size()>=8,"supply count expands safely for more demanding rules")
	check(mode.timer_label.text.contains("03:00"),"custom countdown in HUD")
	mode.advance(1.0,true)
	check(is_equal_approx(mode.food,68.6) and is_equal_approx(mode.water,63.25),"custom drains actually applied")
	for pickup in mode.pickups:
		if pickup.kind=="wood":
			teleport(mode,pickup.node.global_position)
			mode.interact()
	check(mode.wood_stock==5,"collect five required logs")
	teleport(mode,mode.camp.global_position)
	check(mode.interact() and mode.fire_lit and mode.wood_stock==0,"custom wood requirement consumed")
	mode.elapsed=179.0
	mode.food=80.0
	mode.water=80.0
	mode.advance(1.0,true)
	check(mode.outcome=="victory" and mode.elapsed>=180.0,"custom duration controls victory")
	mode.restart()
	check(mode.duration==180.0 and mode.wood_required==5 and mode.elapsed==0.0 and not mode.fire_lit,"restart retains custom survival")
func verify_exploration(mode: Node) -> void:
	check(mode.mission.rules==CUSTOM.exploration and mode.ready_ok,"exploration mission includes rules")
	check(mode.sites.size()==6 and mode.journal_labels.size()==6 and mode.map_markers.size()==6,"six survey stations and aligned journal/map inventory")
	check(not mode.guidance_enabled and mode.direction_label.text.contains("map"),"compass guidance disabled")
	for site in mode.sites:
		teleport(mode,site.node.global_position)
		mode.record_nearby()
	check(mode.complete and mode.surveyed==6 and mode.player.enabled,"all six recorded, free roam retained")
	mode.set_map_open(true)
	await process_frame
	await process_frame
	var panel: Rect2=mode.map_panel.get_global_rect()
	var rects: Array[Rect2]=[]
	var fits:=true
	for label in mode.journal_labels:
		var r: Rect2=label.get_global_rect()
		if not panel.encloses(r) or r.intersects(mode.map_position_label.get_global_rect()): fits=false
		for previous in rects:
			if r.intersects(previous): fits=false
		rects.append(r)
	check(fits and mode.journal_title.text.contains("6/6"),"six recorded journal rows fit independently")
	mode.restart()
	check(mode.surveyed==0 and not mode.complete and not mode.map_open and mode.sites.size()==6 and not mode.guidance_enabled,"restart retains custom expedition")
func verify_mode(mode: Node,id: String) -> void:
	match id:
		"horror": verify_horror(mode)
		"action": verify_action(mode)
		"survival": verify_survival(mode)
		"exploration": await verify_exploration(mode)
func run() -> void:
	root.size=Vector2i(1280,720)
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="standalone":
		var scene: PackedScene=load("res://world.scn")
		var world:=scene.instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		var id: String=args[1]
		var node_name:=id.capitalize()+"Mode"
		var mode:=world.get_node(node_name)
		check(world.find_children("*","MultiMeshInstance3D",true,false).size()>0,"portable vegetation retained")
		await verify_mode(mode,id)
		print("RULES STANDALONE %s: %d errors / %d checks"%[id,failures,checks])
		quit(failures)
		return
	var Rules=load("res://scripts/game_rules.gd")
	var defaults: Dictionary=Rules.defaults()
	check(defaults.size()==5 and defaults.horror.start_charge==25.0 and defaults.action.enemy_limit==6 and defaults.survival.duration==120.0 and defaults.exploration.station_count==4,"all previous mode defaults retained")
	var malformed:={"horror":{"start_charge":NAN,"battery_count":2.5,"enemy_speed":INF,"unknown":7},"action":{"enemy_limit":200,"player_health":true},"survival":{"duration":-20},"exploration":{"guidance":1},"unknown":{}}
	check(Rules.validated(malformed)==defaults,"unknown, nonfinite, invalid types, fractions and out-of-range values default safely")
	check(Rules.validated(CUSTOM)==CUSTOM,"valid custom profile round trip")
	var store: RefCounted=Rules.new()
	store.path="user://rule-limit-test.cfg"
	DirAccess.remove_absolute(store.path)
	var limit_ok:=true
	for i in 35:
		limit_ok=store.write("key_%d"%i,CUSTOM) and limit_ok
	var cfg:=ConfigFile.new()
	cfg.load(store.path)
	check(limit_ok and cfg.get_sections().size()==32 and not cfg.has_section("key_0") and store.read("key_34")==CUSTOM,"bounded profile storage and exact reload")
	DirAccess.remove_absolute(store.path)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://r30-asset-test.cfg"
	app.rules_store.path="user://r30-rules-test.cfg"
	DirAccess.remove_absolute(app.rules_store.path)
	DirAccess.remove_absolute(app.asset_choices.path)
	var world_bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(world_bytes),"real Studio world imported")
	var original_key: String=app.rules_key
	check(original_key.length()==64 and app.mode_rules==defaults and app.rules_button.visible,"world identity, default settings and studio button")
	var world: Node3D=app.current_world
	var snapshot: PackedScene=app.snapshot
	app.open_rules_panel()
	await process_frame
	await process_frame
	var panel: Control=app.rules_panel
	check(is_instance_valid(panel) and panel.tabs.get_tab_count()==5 and not app.rules_button.visible and not world.get_node("Player").enabled,"modal shows five rule tabs and locks movement")
	check(root.get_visible_rect().encloses(panel.get_global_rect()),"studio panel fits viewport")
	var fields:=0
	for mode in IDS:
		fields+=panel.fields[mode].size()
		check(panel.fields[mode].size()==CUSTOM[mode].size(),"every exposed field exists")
	check(fields==18,"all 18 rule controls")
	panel.fields.horror.start_charge.value=15
	check(panel.draft.horror.start_charge==15.0 and app.mode_rules==defaults,"control stages change without touching saved rules")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	check(app.rules_panel==null and app.mode_rules==defaults and app.snapshot==snapshot and app.rules_button.visible,"cancel discards draft")
	app.open_rules_panel()
	panel=app.rules_panel
	panel.tabs.current_tab=1
	panel.fields.action.enemy_limit.value=10
	panel.fields.action.enemy_hits.value=3
	panel.fields.action.start_reserve.value=0
	check(panel.message.text.contains("ammunition"),"impossible ammo combination warns")
	panel.reset_button.pressed.emit()
	check(panel.draft.action==defaults.action and panel.fields.action.enemy_limit.value==6,"reset only selected mode")
	for id in IDS:
		for field in CUSTOM[id]:
			var control: Control=panel.fields[id][field]
			if control is CheckButton: control.button_pressed=CUSTOM[id][field]
			else: control.value=CUSTOM[id][field]
	check(panel.draft==CUSTOM and app.mode_rules==defaults,"all actual UI edits normalize to custom rules")
	check(not app.save_project(args[1]+"/unsaved.zip"),"export refuses unresolved modal draft")
	var invalid: Dictionary=CUSTOM.duplicate(true)
	invalid.horror.start_charge=999.0
	check(not await app.apply_mode_rules(invalid) and app.mode_rules==defaults and app.rules_panel==panel,"invalid application rejected without mutation")
	panel.apply_button.pressed.emit()
	check(app.rules_panel==null and app.mode_rules==CUSTOM and app.rules_store.read(original_key)==CUSTOM and app.snapshot==snapshot,"Save persists exact rules without rebuilding terrain")
	var recipe: Dictionary=load("res://scripts/vegetation_config.gd").default_recipe(app.source_world,0)
	recipe.densities.Grass=20
	recipe.spacing.Grass=1.5
	var rendering: Dictionary=load("res://scripts/vegetation_render_config.gd").defaults()
	rendering.mode="instanced"
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,{"0":recipe},rendering) and app.mode_rules==CUSTOM and app.rules_key==original_key,"asset rebuild preserves separate gameplay rules")
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,app.vegetation_mix,app.render_settings,"wasteland") and app.pack_id=="wasteland" and app.mode_rules==CUSTOM and app.rules_key==original_key,"Wasteland theme switch preserves game rules")
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,app.vegetation_mix,app.render_settings,"default") and app.pack_id=="default" and app.mode_rules==CUSTOM,"Original theme restores without resetting rules")
	for i in IDS.size():
		var id: String=IDS[i]
		check(await app.select_game_mode(i+1),"start configured "+id)
		var mode: Node=app.get(id)
		if not is_instance_valid(mode):
			print("CONFIGURED MODE FAILED ",id," ",app.status.text)
			quit(1)
			return
		check(app.rules_button.visible and app.rules_button.text=="Game Modes","mode chooser available in active mission")
		await verify_mode(mode,id)
		check(app.save_project(args[1]+"/"+id+".zip"),"export configured "+id)
		check(await app.select_game_mode(0) and app.rules_button.visible and app.mode_rules==CUSTOM,"return to Experiment preserves saved rules")
	# Apply & Play is a one-click apply/start path.
	app.open_rules_panel()
	panel=app.rules_panel
	panel.tabs.current_tab=3
	panel.play_button.pressed.emit()
	for _frame in 90:
		if app.game_mode==4 and not app.busy: break
		await process_frame
	check(app.game_mode==4 and app.rules_panel==null and app.exploration.sites.size()==6,"Apply & Play starts selected configured mode")
	check(await app.select_game_mode(0),"return from direct play")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[2])) and app.rules_key!=original_key and app.mode_rules==defaults,"unrelated world starts with defaults")
	check(await app.import_studio_world(world_bytes) and app.rules_key==original_key and app.mode_rules==CUSTOM,"same world reloads exact persisted gameplay rules")
	# Validate impossible ammo combination only against actual terrain.
	var impossible: Dictionary=CUSTOM.duplicate(true)
	impossible.action.enemy_limit=10
	impossible.action.enemy_hits=3
	impossible.action.start_reserve=0
	check(await app.apply_mode_rules(impossible),"save bounded but challenging values")
	check(not await app.select_game_mode(2) and app.game_mode==0 and app.status.text.contains("ammunition"),"unwinnable ammo budget fails safely with explanation")
	check(await app.apply_mode_rules(defaults) and app.mode_rules==defaults,"restore original defaults")
	DirAccess.remove_absolute(app.rules_store.path)
	DirAccess.remove_absolute(app.asset_choices.path)
	print("GAME MODE STUDIO: %d errors / %d checks"%[failures,checks])
	quit(failures)
