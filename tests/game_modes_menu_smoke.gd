extends SceneTree
# Test actual UI signals, not only direct select_game_mode calls.
const Rules=preload("res://scripts/game_rules.gd")
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
	else: print("PASS ",label)
func settle()->void:
	await process_frame
	await process_frame
func press(app:Node,key:Key)->void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	app._input(event)
func wait_mode(app:Node,index:int)->void:
	for i in 180:
		if app.game_mode==index and not app.busy: break
		await physics_frame
	await settle()
func fit(items:Array,bounds:Rect2)->bool:
	var rects:Array[Rect2]=[]
	for control in items:
		if not control.is_visible_in_tree():continue
		var rect:Rect2=control.get_global_rect()
		if not bounds.encloses(rect):return false
		for previous in rects:
			if rect.intersects(previous):return false
		rects.append(rect)
	return true
func run()->void:
	root.size=Vector2i(1280,720)
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	var prefix:="user://r51-chooser-"+str(Time.get_ticks_usec())
	app.rules_store.path=prefix+"-rules.cfg"
	app.asset_choices.path=prefix+"-assets.cfg"
	app.environment_store.path=prefix+"-env.cfg"
	app.audio_store.path=prefix+"-audio.cfg"
	await settle()
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(1);return
	var path:=args[0]
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(path)),"real Studio world imported")
	if app.current_world==null:quit(1);return
	var world:Node3D=app.current_world
	var snapshot:PackedScene=app.snapshot
	var defaults:Dictionary=app.mode_rules.duplicate(true)
	var nav:Control=app.navigation
	check(app.game_mode==0 and app.rules_button.text=="Game Modes" and app.resume_button.text=="Play","Free Play still default")
	check(nav.find_children("*","OptionButton",true,false).is_empty() and nav.find_children("*","Button",true,false).size()==5 and nav.find_children("GameModes","Button",true,false).size()==1,"one Game Modes entry, no mode dropdown")
	press(app,KEY_F3)
	await settle()
	var panel:Control=app.rules_panel
	check(panel!=null and not nav.visible and panel.tabs.get_tab_count()==5,"F3 presents five missions")
	check(not panel.free_play_button.visible and panel.apply_button.visible and panel.active_mode==0,"only relevant actions for Free Play")
	check(panel.play_button.text=="Play Survival Horror" and panel.message.text.is_empty(),"clear primary action with unchanged settings")
	for i in Rules.MODE_IDS.size():
		panel.tabs.current_tab=i
		await settle()
		check(panel.tabs.get_tab_title(i)==Rules.TITLES[i] and panel.play_button.text=="Play "+Rules.TITLES[i],"select "+Rules.TITLES[i]+" without starting")
	root.size=Vector2i(1024,576)
	await settle()
	check(root.get_visible_rect().encloses(panel.get_global_rect()) and fit([panel.reset_button,panel.cancel_button,panel.apply_button,panel.play_button,panel.message],panel.get_global_rect()),"compact viewport chooser fits")
	for i in Rules.MODE_IDS.size():
		var id:String=Rules.MODE_IDS[i]
		panel.tabs.current_tab=i
		await settle()
		var shown:=0
		for field in panel.fields[id].values():
			if field.is_visible_in_tree(): shown+=1
		var more:Button=panel.more_buttons[id]
		var details:Control=panel.extra_sections[id]
		check(shown==2 and not details.visible and more.is_visible_in_tree(),"compact rules "+id)
		check(fit([panel.goal_labels[id],panel.atmosphere_pickers[id],panel.atmosphere_buttons[id],panel.designer_buttons[id],panel.anchor_buttons[id],more],panel.tabs.get_global_rect()),"objective and tools fit "+id)
		more.button_pressed=true
		await settle()
		var all_shown:=true
		for field in panel.fields[id].values():
			if not field.is_visible_in_tree(): all_shown=false
		check(all_shown and details.is_visible_in_tree() and panel.draft==defaults,"expand all rules without edits "+id)
		more.button_pressed=false
		await settle()
		check(not details.visible and panel.changed_modes().is_empty(),"collapse without edits "+id)
	panel.tabs.current_tab=1
	panel.more_buttons.action.button_pressed=true
	panel.fields.action.start_reserve.value=13
	panel.more_buttons.action.button_pressed=false
	check("*" in panel.more_buttons.action.text and panel.draft.action.start_reserve==13 and app.mode_rules==defaults,"collapsed rule change remains visible and staged")
	panel.tabs.current_tab=4
	panel.more_buttons.ridge.button_pressed=true
	panel.fields.ridge.drone_count.value=0
	check("No drones" in panel.goal_labels.ridge.text and "EMP" not in panel.goal_labels.ridge.text,"Signal Ridge objective reflects peaceful settings")
	panel.fields.ridge.drone_count.value=defaults.ridge.drone_count
	panel.tabs.current_tab=1
	check(not panel.extra_sections.action.visible and panel.extra_sections.ridge.visible,"expansion belongs to one mode")
	panel.more_buttons.action.button_pressed=true
	check(panel.fields.action.start_reserve.value==13,"reopening reveals the staged value")
	panel.fields.action.start_reserve.value=defaults.action.start_reserve
	panel.more_buttons.action.button_pressed=false
	panel.more_buttons.ridge.button_pressed=false
	check(not "*" in panel.more_buttons.action.text and panel.draft==defaults,"reverting clears collapsed marker")
	panel.tabs.current_tab=1
	await settle()
	check(panel.apply_button.disabled and panel.tabs.get_global_rect().encloses(panel.atmosphere_buttons.action.get_global_rect()),"compact layout shows atmosphere before scrolling")
	panel.atmosphere_buttons.action.pressed.emit()
	await settle()
	app.environment_panel.apply_button.pressed.emit()
	await settle()
	check(panel.draft==defaults and panel.apply_button.disabled and not app.session_state().draft,"unchanged preview retains inherited lighting")
	var edit:LineEdit=panel.fields.action.enemy_limit.get_line_edit()
	edit.grab_focus()
	edit.edit()
	await settle()
	edit.select_all()
	var key:=InputEventKey.new()
	key.keycode=KEY_3
	key.unicode=51
	key.pressed=true
	root.push_input(key)
	await settle()
	check(edit.has_focus() and panel.draft.action.enemy_limit==3 and not panel.apply_button.disabled,"typing a valid number enables Apply before focus leaves")
	edit.release_focus()
	await settle()
	check(panel.play_button.text=="Apply & Play" and panel.message.text.begins_with("Rules changed") and app.mode_rules==defaults,"edit changes explicit primary action without saving")
	check(panel.tabs.get_tab_title(1)=="Action FPS *" and panel.field_labels.action.enemy_limit.has_theme_color_override("font_color") and not panel.apply_button.disabled,"edited tab and field marked")
	panel.fields.action.enemy_limit.value=defaults.action.enemy_limit
	check(panel.tabs.get_tab_title(1)=="Action FPS" and not panel.field_labels.action.enemy_limit.has_theme_color_override("font_color") and panel.message.text=="" and panel.apply_button.disabled,"manual reversion clears every marker")
	panel.tabs.current_tab=0
	panel.atmosphere_pickers.horror.item_selected.emit(1)
	check(panel.message.text.begins_with("Atmosphere changed") and panel.atmosphere_labels.horror.has_theme_color_override("font_color"),"Horror world override marks atmosphere only")
	panel.atmosphere_pickers.horror.item_selected.emit(0)
	check(panel.draft==defaults and panel.tabs.get_tab_title(0)=="Survival Horror","return to automatic darkness removes override")
	panel.atmosphere_buttons.horror.pressed.emit()
	await settle()
	app.environment_panel.change("sun_energy",0.31)
	app.environment_panel.apply_button.pressed.emit()
	await settle()
	check(panel.visible and panel.tabs.get_tab_title(0)=="Survival Horror *" and panel.message.text.contains("Atmosphere changed") and panel.message.text.contains("Apply") and app.mode_rules==defaults,"nested preview returns with apply guidance and no write")
	panel.fields.horror.start_charge.value=19
	check(panel.message.text.begins_with("Rules and atmosphere changed"),"both kinds of change shown together")
	panel.tabs.current_tab=1
	check(panel.message.text.contains("Survival Horror") and panel.message.text.ends_with("starts Action FPS."),"clean tab explains which mode will be saved and which will start")
	panel.fields.action.enemy_limit.value=10
	panel.fields.action.enemy_hits.value=3
	await settle()
	check(panel.message.text.contains("ammunition") and panel.message.text.contains("all marked modes") and panel.message.text.contains("Action FPS"),"ammo warning coexists with apply scope")
	check(fit([panel.tabs,panel.message,panel.reset_button,panel.cancel_button,panel.apply_button,panel.play_button],panel.get_global_rect()),"multi-mode feedback and warning fit compact viewport")
	panel.reset_button.pressed.emit()
	check(panel.changed_modes().keys()==["horror"] and panel.tabs.get_tab_title(1)=="Action FPS" and panel.tabs.get_tab_title(0)=="Survival Horror *","reset keeps other tab pending")
	panel.fields.action.enemy_limit.value=3
	panel.cancel_button.pressed.emit()
	check(app.discard_dialog.visible and app.discard_dialog.dialog_text.contains("Action FPS") and app.discard_dialog.dialog_text.contains("Survival Horror") and not app.discard_dialog.dialog_text.contains("Exploration"),"discard lists exactly the affected modes")
	app.discard_dialog.get_cancel_button().pressed.emit()
	await settle()
	check(panel.visible and panel.changed_modes().size()==2 and panel.fields.action.enemy_limit.value==3,"keep editing retains both marked drafts")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.rules_panel==null and app.mode_rules==defaults and app.snapshot==snapshot and not FileAccess.file_exists(app.rules_store.path),"cancel leaves file, rules and world unchanged")
	app.rules_button.pressed.emit()
	panel=app.rules_panel
	panel.tabs.current_tab=1
	panel.play_button.pressed.emit()
	await wait_mode(app,2)
	check(app.game_mode==2 and app.action!=null and app.current_world==world and app.snapshot==snapshot,"quick Play launches real default mission without rebuilding")
	check(not FileAccess.file_exists(app.rules_store.path),"unchanged quick Play needs no settings write")
	if not is_instance_valid(app.action):quit(1);return
	var mission:Node3D=app.action
	var player:Node=world.get_node("Player")
	var hp:int=mission.health
	app.rules_button.pressed.emit()
	await settle()
	panel=app.rules_panel
	check(panel!=null and panel.active_mode==2 and panel.tabs.current_tab==1 and panel.play_button.text=="Resume","active mission preselected")
	check(panel.free_play_button.visible and not panel.reset_button.visible and not panel.apply_button.visible and panel.fields.action.is_empty() and panel.atmosphere_buttons.is_empty(),"active mission chooser has no editable rule draft")
	check(panel.more_buttons.is_empty() and panel.extra_sections.is_empty() and panel.behavior.disabled,"review shows saved settings without editing controls")
	check(not mission.is_processing_input() and not mission.is_physics_processing() and not mission.hud.visible and not player.enabled,"menu pauses mission input, simulation and HUD")
	panel.tabs.current_tab=2
	panel.play_button.pressed.emit()
	await settle()
	check(app.mode_confirmation.visible and app.pending_mode==3 and app.action==mission and mission.health==hp,"switch requires confirmation without losing mission")
	app.mode_confirmation.get_cancel_button().pressed.emit()
	await settle()
	check(app.pending_mode==-1 and app.rules_panel==panel and app.action==mission and not mission.is_processing_input(),"cancel confirmation leaves menu and mission unchanged")
	panel.cancel_button.pressed.emit()
	await settle()
	check(app.rules_panel==null and app.action==mission and mission.health==hp and mission.is_processing_input() and mission.is_physics_processing() and mission.hud.visible and player.enabled,"Back restores paused mission")
	# A same-mode selection resumes, rather than recreating the mission.
	press(app,KEY_F3)
	panel=app.rules_panel
	panel.play_button.pressed.emit()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	await settle()
	check(app.rules_panel==null and app.action==mission and mission.health==hp and mission.hud.visible,"same-mode Resume preserves mission")
	# A finished mission remains finished after merely opening and closing the menu.
	mission.finish("defeat")
	app.rules_button.pressed.emit()
	panel=app.rules_panel
	check(panel.play_button.text=="Replay","finished mission offers Replay")
	press(app,KEY_ESCAPE)
	await settle()
	check(app.rules_panel==null and mission.outcome=="defeat" and not player.enabled,"Escape preserves finished state")
	app.rules_button.pressed.emit()
	panel=app.rules_panel
	panel.play_button.pressed.emit()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	await settle()
	check(app.action==mission and mission.outcome=="playing" and player.enabled,"Replay restarts the same mission")
	app.rules_button.pressed.emit()
	panel=app.rules_panel
	panel.tabs.current_tab=3
	panel.play_button.pressed.emit()
	await settle()
	app.mode_confirmation.get_ok_button().pressed.emit()
	await wait_mode(app,4)
	check(app.game_mode==4 and app.exploration!=null and app.action==null and app.snapshot==snapshot,"confirmed mode switch starts new mission on same world")
	if not is_instance_valid(app.exploration):quit(1);return
	app.exploration.set_map_open(true)
	app.open_rules_panel()
	check(app.rules_panel==null,"map and mode chooser cannot own UI together")
	app.exploration.set_map_open(false)
	app.rules_button.pressed.emit()
	panel=app.rules_panel
	panel.free_play_button.pressed.emit()
	await settle()
	app.mode_confirmation.get_ok_button().pressed.emit()
	await wait_mode(app,0)
	check(app.game_mode==0 and app.exploration==null and app.rules_panel==null and app.current_world==world and app.snapshot==snapshot,"return to Free Play preserves world")
	app.rules_button.pressed.emit()
	panel=app.rules_panel
	check(panel.tabs.current_tab==3,"Free Play remembers the mode tab")
	panel.tabs.current_tab=1
	panel.tabs.current_tab=3
	panel.fields.exploration.guidance.button_pressed=false
	panel.tabs.current_tab=1
	panel.fields.action.enemy_limit.value=3
	panel.play_button.pressed.emit()
	await wait_mode(app,2)
	check(app.game_mode==2 and app.mode_rules.action.enemy_limit==3 and app.rules_store.read(app.rules_key)==app.mode_rules,"Apply & Play persists exact changed rules then starts")
	check(not app.mode_rules.exploration.guidance and app.rules_store.read(app.rules_key).exploration.guidance==false,"Apply & Play saves the other marked tab as well")
	check(is_instance_valid(app.action) and app.action.mission.rules.enemy_limit==3,"generated mission uses saved rules")
	var old_action:Node=app.action
	press(app,KEY_F3)
	panel=app.rules_panel
	panel.tabs.current_tab=4
	await settle()
	check(panel.edit_button.text=="Edit Signal Ridge…" and panel.fields.ridge.is_empty(),"selected mode has a direct edit path")
	check(fit([panel.free_play_button,panel.edit_button,panel.cancel_button,panel.play_button,panel.message],panel.get_global_rect()),"read-only footer fits")
	panel.edit_button.pressed.emit()
	await settle()
	check(app.mode_confirmation.visible and app.action==old_action and app.pending_edit_tab==4,"edit requires confirmation")
	app.mode_confirmation.get_cancel_button().pressed.emit()
	await settle()
	check(app.action==old_action and app.rules_panel==panel and app.pending_mode==-1 and app.pending_edit_tab==-1,"cancel leaves mission and chooser intact")
	panel.edit_button.pressed.emit()
	await settle()
	app.mode_confirmation.get_ok_button().pressed.emit()
	await wait_mode(app,0)
	check(app.game_mode==0 and app.rules_panel!=null and app.rules_panel.tabs.current_tab==4 and not app.rules_panel.fields.ridge.is_empty(),"confirm opens selected editable tab")
	check(app.current_world==world and app.snapshot==snapshot and app.rules_panel.draft==app.mode_rules,"edit preserves world and saved rules")
	press(app,KEY_ESCAPE)
	await settle()
	check(app.rules_panel==null and app.navigation.visible,"escape from editor returns to Free Play")
	for suffix in ["-rules.cfg","-assets.cfg","-env.cfg","-audio.cfg"]:
		DirAccess.remove_absolute(prefix+suffix)
	print("R79 GAME MODES: ",checks-errors,"/",checks," passed")
	quit(errors)
