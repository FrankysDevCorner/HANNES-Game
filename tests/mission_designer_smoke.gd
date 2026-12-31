extends SceneTree
# Also executed by a clean Godot process in each standalone export.
const MODES=["horror","action","survival","exploration"]
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,caption:String)->void:
	checks+=1
	if ok: print("PASS ",caption)
	else:
		push_error(caption)
		errors+=1

func stand(m:Node,point:Vector3)->void:
	m.player.global_position=point+Vector3.UP
	m.player.velocity=Vector3.ZERO

func exercise(m:Node,id:String)->void:
	m.set_physics_process(false)
	m.player.set_physics_process(false)
	m.restart()
	var q:RefCounted=m.sequence
	var initial:Dictionary=m.mission.duplicate(true)
	check(q!=null and q.cursor==0 and q.steps.size()==initial.rules.sequence.size(),"compiled mission")
	match id:
		"action":
			check(q.kind=="reach" and q.ring.visible and q.target==m.positions[m.mission.ammo[0]],"active location")
			stand(m,q.target)
			m.advance(.1,false)
			check(q.cursor==0,"pause ignores reach")
			m.advance(.1,true)
			check(q.kind=="hold" and q.remaining==10,"activate hold")
			m.advance(1.0,true)
			m.advance(.5,false)
			check(q.remaining==9,"only active time counts")
			stand(m,m.positions[0])
			m.advance(.5,true)
			check(q.remaining==9,"leaving area pauses hold")
			for i in m.enemies.size():
				for hit in m.enemy_hitpoints: m.damage_enemy(i)
			check(m.remaining==0 and m.outcome=="playing" and q.kind=="hold","early eliminations do not bypass later steps")
			stand(m,q.target)
			for i in 90: m.advance(.1,true)
			check(q.kind=="clear","timer complete")
			m.advance(.1,true)
			check(q.kind=="reach" and q.target==m.positions[0] and m.outcome=="playing","return trip required")
			stand(m,q.target)
			m.advance(.05,true)
			check(m.outcome=="victory" and q.done(),"custom victory")
		"horror":
			check(q.kind=="reach" and m.stage=="reach" and not m.can_use(),"prep locked until arrival")
			stand(m,q.target)
			m.advance(.1,true)
			check(m.stage=="cabinet" and q.kind=="cabinet","fuse enabled")
			stand(m,m.cabinet.position)
			m.interact()
			m.advance(.5,true)
			m.interact()
			check(q.kind=="antenna" and m.stage=="antenna","fuse collected")
			stand(m,m.antenna.position)
			m.interact()
			m.advance(1.0,true)
			check(q.kind=="hold" and m.stage=="hold","antenna linked")
			stand(m,q.target)
			m.advance(5.0,true)
			check(m.stage=="relay" and q.kind=="relay","relay unlocked")
			m.interact()
			check(m.stage=="extract" and q.kind=="extract","relay activated")
			stand(m,m.target_position())
			m.interact()
			check(m.outcome=="escaped" and q.done(),"escape")
		"survival":
			check(q.kind=="collect","supply step")
			stand(m,q.target)
			m.interact()
			m.advance(.1,true)
			check(q.kind=="fire","water collected")
			for i in m.mission.wood:
				stand(m,m.positions[i])
				m.interact()
			stand(m,m.camp.position)
			m.interact()
			m.advance(.1,true)
			check(q.kind=="hold" and m.fire_lit,"fire lit")
			m.advance(10,true)
			check(q.kind=="rescue" and m.outcome=="playing","rescue still pending")
			m.advance(20,true)
			check(q.done() and m.outcome=="victory","rescue")
		"exploration":
			stand(m,m.sites[0].node.position)
			check(not m.record_nearby() and q.cursor==0,"reject wrong survey order")
			while q.kind=="record":
				stand(m,q.target)
				if not m.record_nearby():
					check(false,"survey in order")
					return
			check(q.kind=="reach" and m.surveyed==4 and not m.complete,"return after survey")
			stand(m,q.target)
			m.set_map_open(true)
			m.tick_sequence(.1)
			check(not q.done() and m.goal_marker.visible,"map pauses and marks goal")
			m.set_map_open(false)
			m.tick_sequence(.1)
			check(m.complete and q.done() and not m.goal_marker.visible,"survey complete")
	check(m.mission==initial,"mission data immutable")
	m.restart()
	check(not q.done() and q.cursor==0 and m.player.enabled,"restart restores first step")
	m.player.set_physics_process(true)

func editor(app:Node,args:PackedStringArray)->void:
	var prefix:="user://r72-"+str(Time.get_ticks_usec())
	app.rules_store.path=prefix+"-rules.cfg"
	app.asset_choices.path=prefix+"-assets.cfg"
	app.audio_store.path=prefix+"-audio.cfg"
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import neutral world")
	var defaults:Dictionary=app.mode_rules.duplicate(true)
	check(not defaults.action.has("sequence"),"classic default")
	for invalid in [["bad"],["kill:enemies_11"],["clear","clear"],["clear","kill:enemies_1"],["hold:start:99"],[123],[],["clear",{}]]:
		var bad:=defaults.duplicate(true)
		bad.action.sequence=invalid
		check(not await app.apply_mode_rules(bad),"reject "+str(invalid))
	app.open_rules_panel()
	var parent:Control=app.rules_panel
	parent.tabs.current_tab=1
	parent.designer_buttons.action.pressed.emit()
	await process_frame
	await process_frame
	var panel:Control=app.designer_panel
	check(app.active_editor()==panel and not parent.visible and not app.session_state().draft,"isolated child")
	panel.example.pressed.emit()
	check(app.session_state().draft and panel.draft.steps.size()==4 and not panel.use.disabled,"example")
	panel.down.pressed.emit()
	check(panel.draft.steps[0]=="hold:ammo_1:10","move down")
	panel.up.pressed.emit()
	check(panel.draft.steps[0]=="reach:ammo_1","move up")
	panel.remove.pressed.emit()
	check(panel.draft.steps.size()==3,"delete")
	panel.undo.pressed.emit()
	check(panel.draft.steps.size()==4,"undo")
	panel.reset.pressed.emit()
	check(not panel.draft.custom and panel.draft.steps==["clear"],"restore default")
	panel.select_step(0)
	panel.action.select(0)
	panel.action.item_selected.emit(0)
	panel.add.pressed.emit()
	check(panel.draft.steps==["clear","reach:start"],"add return via picker")
	panel.action.select(1)
	panel.action.item_selected.emit(1)
	panel.seconds.select(0)
	panel.replace.pressed.emit()
	check(panel.draft.steps==["clear","hold:start:5"],"replace via picker")
	app.request_editor_close()
	check(app.discard_target==panel and app.discard_dialog.visible,"cancel guard")
	app.discard_dialog.hide()
	app.discard_dialog.confirmed.emit()
	await process_frame
	check(parent.visible and parent.draft==defaults,"discard isolates parent")
	parent.change("horror","require_fuse",true)
	parent.change("horror","link_antenna",true)
	parent.change("survival","duration",30.0)
	parent.change("action","anchors",{"ammo_1":[.62,.45]})
	for i in 4:
		parent.tabs.current_tab=i
		parent.designer_buttons[MODES[i]].pressed.emit()
		panel=app.designer_panel
		panel.example.pressed.emit()
		if i==0:
			panel.move_step(1)
			panel.move_step(1)
			panel.select_step(1)
			panel.move_step(-1)
			check(panel.use.disabled,"bad horror order blocked")
			panel.example.pressed.emit()
		panel.use.pressed.emit()
		check(parent.draft[MODES[i]].has("sequence") and app.mode_rules==defaults,"stage "+MODES[i])
		await process_frame
	parent.fields.exploration.station_count.value=2
	check(parent.draft.exploration.station_count==4 and parent.draft.exploration.has("sequence"),"protect referenced slots")
	check(await app.apply_mode_rules(parent.draft,2),"apply and play")
	var path:=args[1].path_join("sequence.hannesworld")
	check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)) and app.game_mode==2,"round trip")
	check(app.mode_rules.action.anchors.has("ammo_1") and app.mode_rules.action.sequence.size()==4,"preserve pin and steps")
	for i in 4:
		check(await app.select_game_mode(i+1),"start "+MODES[i])
		await physics_frame
		var m:Node=app.active_mission()
		if m==null: return
		check(app.save_project(args[1].path_join(MODES[i]+".zip")),"export "+MODES[i])
		exercise(m,MODES[i])
		await app.select_game_mode(0)
		await physics_frame
	var single:Dictionary=app.mode_rules.duplicate(true)
	single.action.sequence=["kill:enemies_2"]
	check(await app.apply_mode_rules(single,2),"single target mission")
	var combat:Node=app.action
	for i in combat.enemy_hitpoints: combat.damage_enemy(1)
	check(combat.outcome=="victory" and combat.remaining>0,"targeted elimination")
	await app.select_game_mode(0)
	app.open_rules_panel()
	app.open_designer("action")
	app.designer_panel.reset.pressed.emit()
	app.designer_panel.use.pressed.emit()
	check(not app.rules_panel.draft.action.has("sequence") and app.rules_panel.draft.action.has("anchors"),"restore classic with pins")
	app.close_rules_panel()
	for suffix in ["-rules.cfg","-assets.cfg","-audio.cfg"]: DirAccess.remove_absolute(prefix+suffix)

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args[0]=="standalone":
		var w:Node=load("res://world.scn").instantiate()
		root.add_child(w)
		await physics_frame
		await physics_frame
		exercise(w.get_node(args[1].capitalize()+"Mode"),args[1])
		w.queue_free()
	else:
		var app:Node=load("res://main.tscn").instantiate()
		root.add_child(app)
		await process_frame
		await editor(app,args)
		app.queue_free()
	await create_timer(.3).timeout
	print("R72 MISSION DESIGNER: %d errors / %d checks"%[errors,checks])
	quit(errors)
