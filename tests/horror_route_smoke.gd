extends SceneTree
# Also copied into the exported game, with no editor or planner scripts.
var failures:=0
var checks:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,caption:String)->void:
	checks+=1
	if ok: print("PASS ",caption)
	else:
		failures+=1
		push_error(caption)

func settle()->void:
	await process_frame
	await process_frame

func teleport(h:Node,p:Vector3)->void:
	h.player.global_position=p+Vector3.UP*1.1
	h.player.velocity=Vector3.ZERO

func collect(h:Node)->void:
	teleport(h,h.cabinet.position)
	h.interact()
	h.advance(.4,true)
	h.interact()

func exercise(h:Node)->void:
	var m:Dictionary=h.mission
	var relay:Vector3=h.positions[m.relay]
	check(h.ready_ok and h.stage=="cabinet" and h.remaining==10 and h.fuse.visible and h.door.rotation.y==0,"fresh cabinet and timer")
	check(not h.graph.get_point_path(0,m.cabinet).is_empty() and not h.graph.get_point_path(m.cabinet,m.relay).is_empty() and not m.batteries.has(m.cabinet),"cabinet reachable and separate from batteries")
	teleport(h,relay)
	h.interact()
	check(h.stage=="cabinet" and not h.relay_active,"cannot skip fuse")
	teleport(h,h.cabinet.position)
	h.advance(.1,true)
	check(h.interaction_label.text.contains("Open cabinet"),"nearby use prompt")
	h.interact()
	h.interact()
	h.advance(.5,false)
	check(h.stage=="fuse" and h.fuse.visible and h.door.rotation.y==0,"closed door and pause block pickup")
	h.advance(.4,true)
	check(h.door.rotation.y< -1.5 and h.interaction_label.text.contains("Take fuse"),"animated door reveals pickup")
	h.interact()
	check(h.stage=="relay" and not h.fuse.visible and h.target_position()==relay,"pickup redirects guidance")
	h.interact()
	check(not h.relay_active and h.remaining==10,"distant relay cannot be used")
	teleport(h,relay)
	h.interact()
	h.interact()
	check(h.stage=="transmit" and not h.relay_active and h.remaining==10,"E cannot bypass transmission")
	teleport(h,h.positions[0])
	h.advance(.1,true)
	h.interact()
	check(h.remaining==10 and h.outcome=="playing" and h.interaction_label.text.contains("Return within"),"out of range pauses without granting extraction")
	teleport(h,relay)
	h.enemy.position=h.positions[m.route[-3]]
	var start:Vector3=h.enemy.position
	var chest:=start+Vector3.UP*1.1
	h.eyes.look_at(chest)
	h.advance(.25,true)
	check(h.beam_stops_threat and h.enemy.position==start and h.remaining==9.75,"aimed light freezes threat while transmitting")
	check(h.objective_label.text.contains("Threat") and h.interaction_label.text.contains("held in beam"),"in range HUD directs the player toward the threat")
	var wall:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(1.0,3.0,1.0)
	wall.add_child(shape)
	h.add_child(wall)
	wall.global_position=h.eyes.global_position.lerp(chest,.5)
	h.set_physics_process(false)
	h.player.set_physics_process(false)
	await physics_frame
	await physics_frame
	check(not h.in_beam(),"solid cover prevents light from freezing a hidden threat")
	wall.free()
	h.set_physics_process(true)
	h.player.set_physics_process(true)
	h.eyes.rotate_y(PI)
	h.advance(.05,true)
	check(not h.beam_stops_threat and h.enemy.position!=start and h.light_on,"threat pursues outside beam despite powered flashlight")
	var left:float=h.remaining
	start=h.enemy.position
	h.advance(2.0,false)
	check(h.remaining==left and h.enemy.position==start,"pause freezes timer and threat")
	h.enemy.position=relay
	h.toggle_light()
	h.advance(.01,true)
	check(h.outcome=="caught" and not h.player.enabled,"transmission can fail")
	h.restart()
	check(h.remaining==10 and h.fuse.visible and h.stage=="cabinet" and h.door.rotation.y==0 and h.player.enabled,"restart restores the whole sequence")
	collect(h)
	teleport(h,relay)
	h.interact()
	h.enemy.position=h.positions[m.route[-3]]
	h.eyes.look_at(h.enemy.global_position+Vector3.UP*1.1)
	for i in 101: h.advance(.1,true)
	check(h.stage=="extract" and h.relay_active and h.outcome=="playing","completed broadcast unlocks extraction")
	teleport(h,h.positions[0])
	h.interact()
	check(h.outcome=="escaped" and not h.player.enabled,"full route won")

func play_order(h:Node,first:bool)->void:
	var m:Dictionary=h.mission
	check(h.stage==("antenna" if first else "cabinet") and h.next_stop==0,"fresh order matches editor")
	check(h.antenna.position.distance_to(h.cabinet.position)>=5.0 and not h.graph.get_point_path(m.cabinet,m.antenna).is_empty(),"separate connected stations")
	teleport(h,h.cabinet.position if first else h.antenna.position)
	h.interact()
	check(h.next_stop==0 and h.stage==("antenna" if first else "cabinet"),"out-of-order interaction ignored")
	if not first: collect(h)
	teleport(h,h.antenna.position)
	h.interact()
	h.advance(.3,true)
	var angle:float=h.aerial.rotation.y
	h.advance(1.0,false)
	check(h.stage=="aligning" and angle>0 and angle<PI*.5 and angle==h.aerial.rotation.y,"alignment pauses with gameplay")
	h.advance(.6,true)
	check(is_zero_approx(h.aerial.rotation.y) and h.stage==("cabinet" if first else "relay"),"antenna points at relay and unlocks next goal")
	if first: collect(h)
	check(h.stage=="relay" and h.next_stop==2,"both objectives required before relay")
	teleport(h,h.target_position())
	h.interact()
	check(h.outcome=="escaped","ordered objectives lead to victory")
	h.restart()
	check(h.next_stop==0 and h.fuse.visible and h.aerial.rotation.y>1.5,"restart resets both goals")

func check_orders(app:Node,folder:String)->void:
	await app.select_game_mode(0)
	app.open_rules_panel()
	var panel:Control=app.rules_panel
	panel.reset_button.pressed.emit()
	panel.fuse_toggle.button_pressed=true
	panel.antenna_toggle.button_pressed=true
	panel.return_toggle.button_pressed=false
	panel.swap_goals.pressed.emit()
	await settle()
	check(panel.route_label.text.begins_with("Link antenna") and panel.draft.horror.antenna_first,"swap updates the route")
	var bounds:Rect2=panel.tabs.get_global_rect()
	check(bounds.encloses(panel.return_toggle.get_global_rect()) and bounds.encloses(panel.swap_goals.get_global_rect()),"combined controls fit compact chooser")
	panel.apply_button.pressed.emit()
	await settle()
	check(await app.select_game_mode(1),"start antenna first")
	play_order(app.horror,true)
	check(app.save_project(folder+"/antenna.zip"),"standalone export with ordered goals")
	var path:=folder+"/antenna.hannesworld"
	check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)) and app.horror.stage=="antenna","editable world retains order")
	await app.select_game_mode(0)
	app.open_rules_panel()
	panel=app.rules_panel
	panel.swap_goals.pressed.emit()
	panel.apply_button.pressed.emit()
	await settle()
	check(await app.select_game_mode(1),"start fuse first")
	play_order(app.horror,false)
	await app.select_game_mode(0)
	app.open_rules_panel()
	panel=app.rules_panel
	panel.swap_goals.pressed.emit()
	panel.fuse_toggle.button_pressed=false
	check(not panel.swap_goals.visible and not panel.draft.horror.has("antenna_first"),"single goal clears redundant order")
	panel.apply_button.pressed.emit()
	await settle()
	await app.select_game_mode(1)
	var h:Node=app.horror
	teleport(h,h.target_position())
	h.interact()
	h.advance(.9,true)
	check(h.cabinet==null and h.stage=="relay","antenna also works without cabinet")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args[0] in ["standalone","standalone-goals"]:
		var world:Node=load("res://world.scn").instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		if args[0]=="standalone-goals":
			play_order(world.get_node("HorrorMode"),true)
		else:
			await exercise(world.get_node("HorrorMode"))
		print("R61 STANDALONE: %d errors / %d checks"%[failures,checks])
		quit(failures)
		return
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.rules_store.path="user://route-test-%d.cfg"%Time.get_ticks_usec()
	var rules=load("res://scripts/game_rules.gd")
	var archive=load("res://scripts/saved_world.gd")
	var bad:Dictionary=rules.defaults()
	bad.horror.hold_seconds=9.5
	check(archive.decode_rules(bad).is_empty(),"invalid durations rejected in saved worlds")
	var combinations:=0
	for timed in [0,10,20,30]:
		for fuse in [false,true]:
			for finish in [false,true]:
				for mode in (["off","last","first"] if fuse else ["off","last"]):
					var config:Dictionary=rules.defaults()
					if timed>0: config.horror.hold_seconds=timed
					if fuse: config.horror.require_fuse=true
					if finish: config.horror.finish_at_relay=true
					if mode!="off": config.horror.link_antenna=true
					if mode=="first": config.horror.antenna_first=true
					var restored:Dictionary=archive.decode_rules(JSON.parse_string(JSON.stringify(config)))
					if restored==config: combinations+=1
	check(combinations==40,"all 40 objective combinations survive JSON round-trip")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import Studio fixture")
	app.open_rules_panel()
	await settle()
	var p:Control=app.rules_panel
	check(p.return_toggle.button_pressed and not p.fuse_toggle.button_pressed and p.hold_picker.selected==0 and p.apply_button.disabled,"classic defaults")
	root.size=Vector2i(1024,576)
	p.fuse_toggle.button_pressed=true
	p.hold_picker.item_selected.emit(1)
	p.return_toggle.button_pressed=false
	await settle()
	check(p.route_label.text.contains("Find fuse") and p.route_label.text.contains("10 s") and p.route_label.text.ends_with("Finish at relay") and p.tabs.get_tab_title(0).ends_with("*"),"live route and draft marker")
	var bounds:Rect2=p.tabs.get_global_rect()
	check(bounds.encloses(p.fuse_toggle.get_global_rect()) and bounds.encloses(p.return_toggle.get_global_rect()) and bounds.encloses(p.route_hint.get_global_rect()) and not p.hold_picker.get_global_rect().intersects(p.return_toggle.get_global_rect()),"route controls fit compact chooser")
	p.reset_button.pressed.emit()
	check(p.draft==rules.defaults() and p.return_toggle.button_pressed and p.hold_picker.selected==0 and not p.fuse_toggle.button_pressed,"reset restores sparse legacy rules")
	p.fuse_toggle.button_pressed=true
	p.hold_picker.item_selected.emit(1)
	p.cancel_button.pressed.emit()
	app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.mode_rules==rules.defaults(),"cancel leaves no route settings")
	app.open_rules_panel()
	p=app.rules_panel
	p.fuse_toggle.button_pressed=true
	p.hold_picker.item_selected.emit(1)
	p.play_button.pressed.emit()
	for i in 180:
		if app.game_mode==1 and not app.busy: break
		await physics_frame
	check(is_instance_valid(app.horror) and app.rules_store.read(app.rules_key)==app.mode_rules,"Apply & Play persists selected goals")
	if not is_instance_valid(app.horror): quit(1);return
	var original:Dictionary=app.horror.mission.duplicate(true)
	await exercise(app.horror)
	app.open_rules_panel()
	p=app.rules_panel
	check(p.fuse_toggle==null and p.route_label.text.contains("10 s"),"active route visible and read only")
	p.cancel_button.pressed.emit()
	await settle()
	check(app.save_project(args[1]+"/route.zip"),"export after winning")
	var path:=args[1]+"/route.hannesworld"
	check(app.save_editable_world(path),"save editable world")
	var loaded:bool=await app.load_editable_world(FileAccess.get_file_as_bytes(path))
	check(loaded and app.game_mode==1 and app.horror.stage=="cabinet" and app.horror.mission==original,"saved world reopens with deterministic fresh route")
	await app.select_game_mode(0)
	var instant:Dictionary=rules.defaults()
	instant.horror.finish_at_relay=true
	check(await app.apply_mode_rules(instant,1),"start instant variant")
	var h:Node=app.horror
	teleport(h,h.target_position())
	h.interact()
	check(h.outcome=="escaped" and not h.extraction_indicator.visible and h.result_label.text.contains("SIGNAL SENT"),"optional return removed")
	await app.select_game_mode(0)
	instant.horror.hold_seconds=20
	await app.apply_mode_rules(instant,1)
	h=app.horror
	teleport(h,h.target_position())
	h.interact()
	h.enemy.position=h.positions[h.mission.route[-3]]
	h.eyes.look_at(h.enemy.global_position+Vector3.UP*1.1)
	for i in 201: h.advance(.1,true)
	check(h.outcome=="escaped" and h.relay_active,"timed no-return route completes at relay")
	await check_orders(app,args[1])
	DirAccess.remove_absolute(app.rules_store.path)
	print("R61 ROUTE: %d errors / %d checks"%[failures,checks])
	quit(failures)
