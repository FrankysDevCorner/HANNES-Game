extends SceneTree
# Same run in the developer project, shipped PCK and exported scenes.
var checks:=0
var errors:=0
const MODES:=["horror","action","survival","exploration","ridge"]
func _initialize()->void: call_deferred("run")
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(what)
func settle()->void:
	for i in 5: await process_frame

func exercise(m:Node,mode:String)->void:
	var e:RefCounted=m.world_events
	check(e!=null and e.fired.is_empty() and e.clock==0,mode+" initial")
	if e==null: return
	var env:WorldEnvironment=m.get_parent().get_node("Environment")
	var original:=env.environment
	var sun:DirectionalLight3D=m.get_parent().get_node("Sun")
	var before:=sun.light_energy
	var birds:AudioStreamPlayer=m.get_parent().get_node("Ambience/woodland")
	var volume:=birds.volume_db
	m.player.global_position=Vector3(900,30,900)
	match mode:
		"ridge": m.advance(8,false,false)
		"exploration": m._physics_process(8)
		_: m.advance(8,false)
	check(e.clock==0 and e.fired.is_empty(),mode+" paused")
	match mode:
		"ridge": m.advance(.1,true,false)
		"exploration": e.tick(.1)
		_: m.advance(.1,true)
	check(is_equal_approx(e.clock,.1),mode+" active clock")
	e.tick(2.9-.1)
	check(e.fired.is_empty(),mode+" before deadline")
	e.tick(.1)
	check(e.fired.size()==1 and e.banner.visible and birds.volume_db==-80,mode+" mist starts")
	e.tick(2)
	check(env.environment!=original and env.environment.fog_enabled and env.environment.fog_density>=.084,mode+" fog")
	m.player.global_position=e.targets[0]+Vector3.UP
	e.tick(.1)
	check(e.fired.size()==2 and sun.light_energy<before,mode+" proximity")
	e.tick(.1)
	check(e.fired.size()==2,mode+" once")
	match mode:
		"horror": m.complete_relay()
		"action":
			for i in int(m.enemies[0].hp): m.damage_enemy(0)
		"survival":
			m.wood_stock=m.wood_required
			m.interact()
		"exploration": m.record_nearby()
		"ridge":
			m.cells=m.mission.rules.charge_cost
			m.power(0)
	check(e.fired.size()==3 and is_instance_valid(e.beacon) and e.banner.text=="Beacon online",mode+" milestone")
	check(env.environment==original and is_equal_approx(before,sun.light_energy) and is_equal_approx(volume,birds.volume_db),mode+" restore")
	e.tick(5)
	check(not e.banner.visible and e.fired.size()==3,mode+" timeout")
	m.restart()
	check(e.fired.is_empty() and e.clock==0 and e.beacon==null,mode+" restart")
	m.player.global_position=Vector3(900,30,900)
	e.tick(4)
	check(e.fired.size()==1 and env.environment!=original,mode+" rearmed")

func editor(app:Node,args:PackedStringArray)->void:
	var events=load("res://scripts/world_events.gd")
	var folder:=args[1]
	app.rules_store.path=folder.path_join("events.cfg")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	var raw:Dictionary=events.make_rule()
	for item in [{"trigger":"bogus"},{"value":1.2},{"value":INF},{"value":601},{"text":"line\nbreak"},{"text":"a".repeat(65)},{"effect":"exec"},{"extra":true}]:
		var bad:=raw.duplicate()
		bad.merge(item,true)
		check(events.validated([bad]).is_empty(),"invalid rule "+str(item))
	var many:=[]
	for i in 9: many.append(raw)
	check(events.validated(many).is_empty(),"bounded list")
	app.open_audio_panel()
	var audio:Dictionary=app.audio_config.duplicate(true)
	audio.world.woodland=42
	check(await app.apply_audio_config(audio),"enable birds")
	app.open_rules_panel()
	var p:Control=app.rules_panel
	p.event_buttons.horror.pressed.emit()
	var ui:Control=p.event_panel
	ui.example_button.pressed.emit()
	ui.add_button.pressed.emit()
	ui.effect.select(5)
	ui.effect.item_selected.emit(5)
	check(ui.accept_button.disabled,"empty message blocked")
	ui.note.text="Uplink ready"
	ui.note.text_changed.emit(ui.note.text)
	check(not ui.accept_button.disabled and ui.draft[2].text=="Uplink ready","message only")
	ui.remove_button.pressed.emit()
	for i in 7: ui.add_button.pressed.emit()
	check(ui.draft.size()==8 and ui.add_button.disabled,"eight event cap")
	for i in 6: ui.remove_button.pressed.emit()
	await settle()
	check(app.active_editor()==ui and ui.draft.size()==2 and not p.draft.horror.has("events"),"child draft")
	app.request_editor_close()
	check(app.discard_dialog.visible,"guard")
	app.discard_dialog.hide()
	app.discard_dialog.confirmed.emit()
	await settle()
	check(p.event_panel==null and app.active_editor()==p and not p.draft.horror.has("events"),"discard child")
	for i in MODES.size():
		var id:String=MODES[i]
		p.tabs.current_tab=i
		p.event_buttons[id].pressed.emit()
		ui=p.event_panel
		ui.example_button.pressed.emit()
		ui.add_button.pressed.emit()
		ui.trigger.select(1)
		ui.trigger.item_selected.emit(1)
		ui.amount.value=4
		ui.effect.select(1)
		ui.effect.item_selected.emit(1)
		await settle()
		check(ui.draft[2]==events.make_rule("near","outage",4),"edit "+id)
		check(root.get_visible_rect().encloses(ui.get_global_rect()) and ui.amount.visible and ui.accept_button.is_visible_in_tree(),"compact "+id)
		ui.accept_button.pressed.emit()
		check(p.draft[id].events.size()==3 and not app.mode_rules[id].has("events"),"parent draft "+id)
	check(await app.apply_mode_rules(p.draft,1),"apply")
	var path:=folder.path_join("events.hannesworld")
	check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)),"save and reopen")
	for i in MODES.size():
		var id:String=MODES[i]
		check(await app.select_game_mode(i+1),"start "+id)
		var m:Node=app.active_mission()
		exercise(m,id)
		check(app.save_project(folder.path_join(id+".zip")),"export "+id)
		check(await app.select_game_mode(0) and app.current_world.get_node("Ambience/woodland").volume_db>-80,"exit "+id)
		await settle()
	app.open_rules_panel()
	p=app.rules_panel
	p.tabs.current_tab=0
	p.reset_button.pressed.emit()
	check(not p.draft.horror.has("events") and p.draft.ridge.events.size()==3,"scoped reset")
	app.close_rules_panel()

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
	print("R82 WORLD EVENTS: %d errors / %d checks"%[errors,checks])
	quit(0 if errors==0 else 1)
