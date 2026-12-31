extends SceneTree
# Exercise the UI, real planners, portable settings and exported playthrough.
const MODES:=["horror","action","survival","exploration","ridge"]
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func settle()->void:
	for i in 5: await process_frame

func exercise(m:Node,id:String)->void:
	var e:RefCounted=m.world_events
	check(e!=null and e.fired.is_empty() and e.entered.is_empty(),id+" fresh")
	if e==null: return
	var span:Vector3=m.get_parent().get_meta("terrain_shadow_span")
	var center:=Vector2(span.x*.125,-span.z*.125)
	check(e.centers.size()==2 and center.is_equal_approx(e.centers[0]) and center.is_equal_approx(e.centers[1]),id+" world metres")
	var base:=Vector3(center.x,1,center.y)
	m.player.global_position=base+Vector3.RIGHT*4.1
	e.tick(.1)
	check(e.fired.is_empty() and e.entered.is_empty(),id+" starting outside never fires exit")
	m.player.global_position=base+Vector3.RIGHT*4
	e.tick(.1)
	check(e.fired.size()==1 and e.fired.has(0) and e.entered.has(1),id+" boundary included")
	m.player.global_position=base+Vector3.UP*30
	e.tick(.2)
	check(e.fired.size()==1 and e.saved_env!=null,id+" horizontal distance")
	m.player.global_position=base+Vector3.FORWARD*4.1
	e.tick(.1)
	check(e.fired.size()==2 and e.saved_env==null and e.banner.text=="Outside",id+" leaving restores")
	m.player.global_position=base
	e.tick(.1)
	check(e.fired.size()==2 and e.saved_env==null,id+" no repeat")
	m.restart()
	check(e.entered.is_empty() and e.fired.is_empty(),id+" restart clears both")
	m.player.global_position=base
	e.tick(.1)
	check(e.fired.size()==1 and e.entered.has(1),id+" spawn inside")
	m.restart()
	m.player.global_position=base+Vector3.LEFT*6
	e.tick(.2)
	check(e.fired.is_empty(),id+" previous visit forgotten")

func click(view:Control,at:Vector2,key:=MOUSE_BUTTON_LEFT)->void:
	var ev:=InputEventMouseButton.new()
	ev.button_index=key
	ev.pressed=true
	ev.position=at
	view._gui_input(ev)
	ev.pressed=false
	view._gui_input(ev)

func editor(app:Node,args:PackedStringArray)->void:
	var catalog=load("res://scripts/world_events.gd")
	var folder:=args[1]
	check(catalog.zone_point([.25,.875],Vector2(200,40))==Vector2(-50,15),"non-square terrain")
	var sample:Dictionary=catalog.make_rule("enter","mist",4)
	for bad in [null,"0,0",{},[],[0],[1,1,1],[false,0],[1.01,0],[0,-.01],[NAN,0],[0,INF]]:
		sample.center=bad
		check(catalog.validated([sample]).is_empty(),"malformed zone")
	sample.center=[0,1]
	check(catalog.validated([sample]).size()==1,"corners allowed")
	for radius in [0,1.1,101]:
		sample.value=radius
		check(catalog.validated([sample]).is_empty(),"invalid radius")
	sample.value=4
	sample.trigger="near"
	check(catalog.validated([sample]).is_empty(),"center rejected on legacy triggers")
	app.rules_store.path=folder.path_join("zones.cfg")
	app.asset_choices.path=folder.path_join("zone-assets.cfg")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	app.open_rules_panel()
	var p:Control=app.rules_panel
	p.event_buttons.horror.pressed.emit()
	var ui:Control=p.event_panel
	ui.zone_button.pressed.emit()
	await settle()
	check(ui.zone_map.ready_map and ui.zone_map.relief!=null and ui.zone_map.start.is_finite(),"terrain markers")
	check(ui.accept_button.disabled and ui.exit_button.disabled,"requires a center")
	click(ui.zone_map,Vector2.ZERO)
	check(not ui.draft[0].has("center"),"outside ignored")
	click(ui.zone_map,ui.zone_map.screen(ui.zone_map.start))
	check(ui.zone_hint.text.contains("Starts inside"),"spawn warning")
	var drag:=InputEventMouseButton.new()
	drag.button_index=MOUSE_BUTTON_LEFT
	drag.pressed=true
	drag.position=ui.zone_map.screen(ui.zone_map.start)
	ui.zone_map._gui_input(drag)
	var move:=InputEventMouseMotion.new()
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	move.position=ui.zone_map.screen(ui.zone_map.extent*Vector2(.25,-.25))
	ui.zone_map._gui_input(move)
	check(Vector2(ui.draft[0].center[0],ui.draft[0].center[1]).is_equal_approx(Vector2(.75,.25)),"drag updates center")
	ui.trigger.item_selected.emit(4)
	check(ui.draft[0].has("center") and ui.draft[0].trigger=="exit","keep center when changing direction")
	ui.trigger.item_selected.emit(0)
	check(not ui.draft[0].has("center") and ui.list_page.visible and ui.draft[0].value==3,"switch to time")
	ui.trigger.item_selected.emit(3)
	check(ui.accept_button.disabled,"new center required")
	app.request_editor_close()
	check(app.discard_dialog.visible,"child discard")
	app.discard_dialog.hide()
	app.discard_dialog.confirmed.emit()
	await settle()
	check(p.event_panel==null and not p.draft.horror.has("events"),"discard stayed local")
	var original:=Vector2.ZERO
	for i in MODES.size():
		var id:String=MODES[i]
		p.tabs.current_tab=i
		p.event_buttons[id].pressed.emit()
		ui=p.event_panel
		ui.zone_button.pressed.emit()
		await settle()
		var map:Control=ui.zone_map
		original=map.extent
		check(map.size.y>120 and root.get_visible_rect().encloses(ui.get_global_rect()),"compact layout "+id)
		var point:=original*Vector2(.125,-.125)
		var at:Vector2=map.screen(point)
		click(map,at,MOUSE_BUTTON_WHEEL_UP)
		check(map.zoom>1 and map.local_point(at).is_equal_approx(point),"cursor zoom "+id)
		click(map,at)
		ui.amount.value=4
		check(not ui.accept_button.disabled and ui.draft[0].value==4,"placed "+id)
		ui.exit_button.pressed.emit()
		ui.note.text="Outside"
		ui.note.text_changed.emit("Outside")
		check(ui.draft.size()==2 and ui.draft[1].center==ui.draft[0].center and ui.draft[1].effect=="restore","copy as exit "+id)
		var old_center:Array=ui.draft[0].center.duplicate()
		ui.place_zone([.25,.25])
		check(ui.draft[0].center==old_center and ui.draft[1].center!=old_center,"exit copy independent "+id)
		ui.place_zone(old_center)
		await settle()
		check(ui.list_page.visible and ui.zone_page.visible,"list stays beside map "+id)
		ui.accept_button.pressed.emit()
		check(p.draft[id].events.size()==2 and not app.mode_rules[id].has("events"),"staged "+id)
	check(await app.apply_mode_rules(p.draft),"apply rules")
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,null,null,null,"",1.5),"stretch")
	var path:=folder.path_join("zones.hannesworld")
	check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)),"save and reopen")
	app.open_rules_panel()
	p=app.rules_panel
	p.event_buttons.horror.pressed.emit()
	ui=p.event_panel
	await settle()
	check(ui.zone_map.extent.is_equal_approx(original*1.5) and ui.amount.value==4,"position scales, metres preserved")
	app.request_editor_close()
	app.close_rules_panel()
	for i in MODES.size():
		var id:String=MODES[i]
		check(await app.select_game_mode(i+1),"start "+id)
		var m:Node=app.active_mission()
		exercise(m,id)
		check(app.save_project(folder.path_join(id+".zip")),"export "+id)
		check(await app.select_game_mode(0),"return "+id)
		await settle()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var standalone:=args[0]=="standalone"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1024,576)
	var app:Node=load("res://world.scn" if standalone else "res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	if standalone: exercise(app.get_node(args[1].capitalize()+"Mode"),args[1])
	else: await editor(app,args)
	app.queue_free()
	await create_timer(.4).timeout
	print("R83 EVENT ZONES: %d errors / %d checks"%[errors,checks])
	quit(0 if errors==0 else 1)
