extends SceneTree
# Loaded by path both inside Game and in each independent exported project.
const MODES=["horror","action","survival","exploration"]
const PINS=[
	{"start":[.52,.47],"enemy":[.42,.51],"relay":[.72,.38],"extraction":[.41,.4],"batteries_1":[.47,.54],"cabinet":[.54,.56],"antenna":[.66,.53]},
	{"start":[.52,.47],"enemies_1":[.42,.51],"ammo_1":[.47,.54],"health_2":[.6,.55]},
	{"start":[.52,.47],"camp":[.42,.51],"wood_1":[.47,.54],"food_2":[.6,.55],"water_1":[.66,.53]},
	{"start":[.52,.47],"sites_1":[.42,.51],"sites_2":[.47,.54]}]
var errors:=0
var checks:=0

func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if ok: print("PASS ",label)
	else:
		errors+=1
		push_error(label)

func verify(m:Node,index:int)->void:
	var data:Dictionary=m.mission
	var exact:=true
	for id in PINS[index]:
		var parts:PackedStringArray=id.split("_")
		var slot:int=0
		if parts.size()==2: slot=data[parts[0]][int(parts[1])-1]
		elif id!="start": slot=data[id]
		var at:Vector3=data.positions[slot]
		var uv:Array=PINS[index][id]
		var expected:=(Vector2(uv[0],uv[1])-Vector2(.5,.5))*100
		if Vector2(at.x,at.z).distance_to(expected)>.001: exact=false
	check(exact,MODES[index]+" exact positions including off-grid pins")
	check(m.player.home.origin.is_equal_approx(data.positions[0]+Vector3.UP*1.1),"mission spawn")
	if index<2:
		check(m.navigation.initialized and m.navigation.cells.size()==data.navigation.grid_count,"off-grid vertices do not replace chase cells")
		var enemy:int=data.enemy if index==0 else data.enemies[0]
		check(m.graph.get_id_path(enemy,0).size()>1,"enemy connected to start")
	if index==0:
		m.complete_relay()
		check(m.target_position()==data.positions[data.extraction] and m.get_node("Extraction").position==m.target_position() and data.route[-1]==data.relay,"separate extraction marker and destination")
		m.player.position=m.target_position()+Vector3.UP
		m.interact()
		check(m.outcome=="escaped","manual extraction works")
	if index==1:
		m.restart()
		check(m.enemies[0].node.position.distance_to(data.positions[data.enemies[0]])<.2,"restart uses pinned zombie")
	if index==3: check(data.names[0]=="Survey station 1","manual station has neutral name")

func click(panel:Control,id:String,at:Vector2)->void:
	var i:int=panel.slots.keys().find(id)
	panel.list.select(i)
	panel.list.item_selected.emit(i)
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	event.position=panel.screen(at)
	panel.map_input(event)

func test_bridge(app:Node,fixture:String)->void:
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixture)),"river valley")
	app.open_rules_panel()
	app.open_anchors("action")
	var panel:Control=app.anchors_panel
	check(not panel.update_pins({"enemies_1":[.5,.5]}) and panel.draft.is_empty(),"open water rejected")
	var pins:={"start":[.58,.44],"enemies_1":[.325,.42]}
	check(panel.update_pins(pins),"real bridge connects both banks")
	panel.use.pressed.emit()
	check(await app.apply_mode_rules(app.rules_panel.draft,2),"start cross-bank mission")
	var m:Node=app.action
	if m==null: return
	m.set_physics_process(false)
	var state:Dictionary=m.enemies[0]
	var actor:Node3D=state.node
	for i in range(1,m.enemies.size()): m.enemies[i].hp=0
	var crossed:=false
	var on_deck:=true
	for i in 560:
		m.move_enemy(state,.05,0,m.positions[0])
		if absf(actor.position.x)<3:
			crossed=true
			on_deck=on_deck and absf(actor.position.z+12)<2.5 and absf(actor.position.y-2.53)<.05
		if actor.position.x>7: break
	check(crossed and on_deck and actor.position.x>7,"zombie walks over deck to player bank")

func test_editor(app:Node,args:PackedStringArray)->void:
	var prefix:="user://r71-"+str(Time.get_ticks_usec())
	app.rules_store.path=prefix+"-rules.cfg"
	app.asset_choices.path=prefix+"-assets.cfg"
	app.audio_store.path=prefix+"-audio.cfg"
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import Studio fixture")
	var defaults:Dictionary=app.mode_rules.duplicate(true)
	var free_home:Transform3D=app.current_world.get_node("Player").home
	var malformed:=defaults.duplicate(true)
	malformed.action.anchors={"enemies_50":[.1,.2],"start":[1.1,0],"relay":[0,1],"ammo_1":[true,.2]}
	check(not await app.apply_mode_rules(malformed),"reject invalid roles and UVs")
	app.open_rules_panel()
	var parent:Control=app.rules_panel
	parent.tabs.current_tab=1
	parent.change("action","senses",true)
	parent.anchor_buttons.action.pressed.emit()
	await process_frame
	await process_frame
	var panel:Control=app.anchors_panel
	check(app.active_editor()==panel and not parent.visible and panel.slots.size()==11,"nested editor")
	# At fit zoom a point 1 m away lands inside the start marker.
	panel.zoom=5.0
	click(panel,"enemies_1",Vector2(1,0))
	panel.fit()
	check(panel.draft.is_empty() and "clearance" in panel.status.text,"reject spawn camping")
	click(panel,"start",Vector2(-55,0))
	check(panel.draft.is_empty(),"reject outside")
	click(panel,"enemies_1",Vector2(-8,1))
	check(panel.draft.size()==1 and app.session_state().draft,"map click and host guard")
	click(panel,"ammo_1",Vector2(-8,1))
	check(panel.draft.size()==1,"reject duplicate")
	panel.select_slot(panel.slots.keys().find("enemies_1"))
	panel.clear.pressed.emit()
	check(panel.draft.is_empty(),"automatic restores one slot")
	panel.undo.pressed.emit()
	check(panel.draft.size()==1,"undo")
	panel.reset.pressed.emit()
	check(panel.draft.is_empty(),"reset all")
	panel.undo.pressed.emit()
	app.request_editor_close()
	check(app.discard_dialog.visible and app.discard_target==panel,"guard child draft")
	app.discard_dialog.hide()
	app.discard_dialog.confirmed.emit()
	await process_frame
	check(parent.visible and parent.draft.action.senses and not parent.draft.action.has("anchors") and app.mode_rules==defaults,"discard only child")
	parent.change("horror","require_fuse",true)
	parent.change("horror","link_antenna",true)
	for i in 4:
		parent.tabs.current_tab=i
		parent.anchor_buttons[MODES[i]].pressed.emit()
		panel=app.anchors_panel
		await process_frame
		await process_frame
		check(panel.update_pins(PINS[i]),MODES[i]+" placement "+panel.status.text)
		if panel.draft.is_empty():
			print(panel.status.text)
			return
		var grid:int=panel.ground.cached_graph.positions.size()
		click(panel,"start",Vector2(-49.9,0))
		check(panel.draft==PINS[i] and panel.ground.cached_graph.positions.size()==grid,"invalid move keeps previous layout")
		panel.use.pressed.emit()
		check(parent.draft[MODES[i]].anchors==PINS[i] and not app.mode_rules[MODES[i]].has("anchors"),"staged per mode")
	check(await app.apply_mode_rules(parent.draft,2),"apply and play")
	var path:=args[1].path_join("pins.hannesworld")
	check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)) and app.game_mode==2,"round trip pinned world")
	for i in 4:
		check(await app.select_game_mode(i+1),"start "+MODES[i])
		await physics_frame
		var m:Node=app.active_mission()
		if m==null: return
		m.set_physics_process(false)
		check(app.save_project(args[1].path_join(MODES[i]+".zip")),"export "+MODES[i])
		verify(m,i)
		await app.select_game_mode(0)
		await physics_frame
		check(app.current_world.get_node("Player").home==free_home,"Free Play unchanged")
	await test_bridge(app,args[0].get_base_dir().path_join("studio-controlled-vegetation.zip"))
	for suffix in ["-rules.cfg","-assets.cfg","-audio.cfg"]: DirAccess.remove_absolute(prefix+suffix)

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args[0]=="standalone":
		var w:Node=load("res://world.scn").instantiate()
		root.add_child(w)
		await physics_frame
		await physics_frame
		var mode:=args[1]
		verify(w.get_node(mode.capitalize()+"Mode"),MODES.find(mode))
		w.queue_free()
	else:
		var app:Node=load("res://main.tscn").instantiate()
		root.add_child(app)
		await process_frame
		await test_editor(app,args)
		app.queue_free()
	await create_timer(.3).timeout
	print("R71 GAMEPLAY ANCHORS: %d errors / %d checks"%[errors,checks])
	quit(errors)
