extends SceneTree
# Designer -> Anchors -> Designer -> Game Modes. Exercise real panel signals
# and protect the distinct undo and discard scopes at every level.
const Rules=preload("res://scripts/game_rules.gd")
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,caption:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(caption)
func settle()->void:
	for i in 4: await process_frame
func fits(items:Array)->bool:
	var seen:Array[Rect2]=[]
	for control in items:
		if not control.is_visible_in_tree(): return false
		var rect:Rect2=control.get_global_rect()
		if not root.get_visible_rect().encloses(rect): return false
		for previous in seen:
			if rect.intersects(previous): return false
		seen.append(rect)
	return true
func click(panel:Control,pos:Vector2)->void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	event.position=pos
	panel.map_input(event)
func discard(app:Node)->void:
	app.discard_dialog.hide()
	app.discard_dialog.confirmed.emit()
	await settle()
func run()->void:
	var args:=OS.get_cmdline_user_args()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1024,576)
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.rules_store.path=args[1].path_join("tools.cfg")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	var saved:Dictionary=app.mode_rules.duplicate(true)
	app.open_rules_panel()
	var parent:Control=app.rules_panel
	for i in Rules.MODE_IDS.size():
		var id:String=Rules.MODE_IDS[i]
		parent.tabs.current_tab=i
		parent.designer_buttons[id].pressed.emit()
		var editor:Control=app.designer_panel
		if id=="action": check(not editor.place_button.visible,"area goal has no point")
		if id=="horror": check(editor.location_id(editor.token())=="relay","fixed relay")
		if id=="survival": check(editor.location_id(editor.token())=="camp","fixed camp")
		if id=="action": editor.example.pressed.emit()
		var key:String=editor.token()
		var slot:String=editor.location_id(key)
		var state:Dictionary=editor.draft.duplicate(true)
		await settle()
		check(fits([editor.list,editor.preview,editor.place_button,editor.action,editor.use,editor.guidance]),id+" designer fits")
		editor.place_button.pressed.emit()
		await settle()
		var pins:Control=app.anchors_panel
		check(app.active_editor()==pins and not editor.visible and not parent.visible,id+" active nested map")
		check(pins.selected==slot and pins.list.is_selected(pins.slots.keys().find(slot)),id+" matching location")
		check(fits([pins.current,pins.canvas,pins.list,pins.clear,pins.status,pins.use]),id+" map fits")
		check(app.session_state().draft==(id=="action"),id+" parent dirty state")
		click(pins,pins.marker_position("start"))
		check(pins.selected=="start" and pins.draft.is_empty(),id+" marker selection keeps positions")
		click(pins,pins.marker_position(slot))
		check(pins.selected==slot and pins.draft.is_empty(),id+" marker selects requested location")
		click(pins,pins.screen(Vector2(-24,17)))
		check(pins.draft.has(slot) and pins.draft.size()==1,id+" pin via open ground")
		pins.use.pressed.emit()
		await settle()
		check(app.active_editor()==editor and editor.visible and editor.token()==key and editor.draft.anchors.has(slot),id+" return to correct step")
		check(editor.draft.steps==state.steps and editor.draft.custom==state.custom and parent.draft==saved,id+" position is local")
		check(editor.list.get_item_text(0).contains("Pinned") and editor.place_button.text=="Move target…",id+" pinned status")
		editor.undo.pressed.emit()
		check(editor.draft==state and not editor.list.get_item_text(0).contains("Pinned"),id+" undo restores step and location")
		if id=="action": editor.undo.pressed.emit()
		app.request_editor_close()
		await settle()
		check(app.active_editor()==parent and not app.session_state().draft,id+" undo allows clean close")
	parent.tabs.current_tab=1
	parent.designer_buttons.action.pressed.emit()
	var designer:Control=app.designer_panel
	designer.example.pressed.emit()
	designer.action.select(1)
	designer.action.item_selected.emit(1)
	check(designer.target.get_selected_metadata()=="ammo_1" and designer.keep.visible and designer.use.disabled,"same target after changing action, guard against losing a preview")
	designer.keep.pressed.emit()
	check(designer.token()=="reach:ammo_1" and not designer.use.disabled and not designer.keep.visible,"restore unchanged step")
	designer.select_step(1)
	designer.seconds.select(2)
	designer.seconds.item_selected.emit(2)
	await settle()
	check(designer.choices.visible and designer.token()=="hold:ammo_1:15" and designer.draft.steps[1]=="hold:ammo_1:10","preview only")
	check(fits([designer.action,designer.target,designer.seconds,designer.guidance,designer.add,designer.replace,designer.keep,designer.status]),"hold controls fit")
	root.size=Vector2i(1280,720)
	designer.place_button.pressed.emit()
	await settle()
	var map:Control=app.anchors_panel
	click(map,map.screen(Vector2(24,-20)))
	app.request_editor_close()
	check(app.discard_target==map and app.discard_dialog.visible,"map owns discard")
	await discard(app)
	check(app.active_editor()==designer and designer.token()=="hold:ammo_1:15" and designer.draft.anchors.is_empty(),"discard preserves preview")
	designer.place_button.pressed.emit()
	await settle()
	map=app.anchors_panel
	click(map,map.screen(Vector2(24,-20)))
	map.use.pressed.emit()
	check(designer.token()=="hold:ammo_1:15" and designer.selected==1 and designer.draft.anchors.has("ammo_1"),"placement preserves preview")
	designer.replace.pressed.emit()
	check(designer.draft.steps[1]=="hold:ammo_1:15" and not designer.choices.visible,"replace commits preview")
	app.request_editor_close()
	check(app.discard_target==designer,"designer owns discard")
	await discard(app)
	check(parent.draft==saved and not app.session_state().draft,"discard mission includes local anchors")
	parent.designer_buttons.action.pressed.emit()
	designer=app.designer_panel
	designer.example.pressed.emit()
	designer.place_button.pressed.emit()
	await settle()
	map=app.anchors_panel
	click(map,map.screen(Vector2(24,-20)))
	map.use.pressed.emit()
	designer.use.pressed.emit()
	check(app.active_editor()==parent and parent.draft.action.anchors.has("ammo_1") and parent.draft.action.sequence.size()==4 and app.mode_rules==saved,"stage both in parent")
	check(await app.apply_mode_rules(parent.draft,2),"apply and play")
	var file:=args[1].path_join("nested.hannesworld")
	check(app.save_editable_world(file) and await app.load_editable_world(FileAccess.get_file_as_bytes(file)),"roundtrip")
	var mission:Dictionary=app.action.mission
	var pos:Vector3=mission.positions[mission.ammo[0]]
	check(Vector2(pos.x,pos.z).distance_to(Vector2(24,-20))<.001 and mission.objectives.size()==4,"saved route uses moved supply")
	print("R80 MISSION TOOLS: ",errors," errors / ",checks," checks")
	quit(errors)
