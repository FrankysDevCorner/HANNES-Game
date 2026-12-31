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

func mouse(map:Control,at:Vector2,down:bool)->void:
	var button:=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_LEFT
	button.pressed=down
	button.position=at
	map._gui_input(button)

func drag(map:Control,start:Vector2,end:Vector2)->void:
	mouse(map,start,true)
	var motion:=InputEventMouseMotion.new()
	motion.position=end
	motion.relative=end-start
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	map._gui_input(motion)
	mouse(map,end,false)

func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1024,576)
	var args:=OS.get_cmdline_user_args()
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.rules_store.path=args[1].path_join("ui.cfg")
	app.asset_choices.path=args[1].path_join("ui-assets.cfg")
	await settle()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	press(app,KEY_F3)
	var p:Control=app.rules_panel
	p.tabs.current_tab=4
	p.event_buttons.ridge.pressed.emit()
	var ui:Control=p.event_panel
	await settle()
	check(ui.generator_button.is_visible_in_tree() and ui.play_button.disabled,"empty start")
	ui.generator_button.pressed.emit()
	await settle()
	check(ui.quick_button.is_visible_in_tree() and ui.zone_map.is_visible_in_tree(),"add stays visible")
	ui.quick_button.pressed.emit()
	ui.switch_button.pressed.emit()
	await settle()
	check(ui.rows.get_child_count()==2 and ui.rows.get_child(1).text.contains("Switch"),"switch listed")
	ui.rows.get_child(0).pressed.emit()
	await settle()
	var map:Control=ui.zone_map
	check(fit([ui.list_page,map,ui.cancel_button,ui.play_button,ui.accept_button],ui.get_global_rect()),"compact layout")
	check(ui.rows.get_child(0).button_pressed and ui.rotate.visible,"selected pair")
	var start:Array=ui.draft.duplicate(true)
	var a:Vector2=map.screen(map.extent*(Vector2(start[0].source[0],start[0].source[1])-Vector2(.5,.5)))
	var b:Vector2=map.screen(map.extent*(Vector2(start[0].target[0],start[0].target[1])-Vector2(.5,.5)))
	drag(map,Vector2(12,12),a)
	check(ui.draft==start,"empty space cannot move an object")
	drag(map,b,b+Vector2(30,0))
	check(ui.draft[0].source==start[0].source and ui.draft[0].target!=start[0].target and ui.draft[1]==start[1],"move only gate")
	drag(map,a,a-Vector2(12,0))
	check(ui.draft[0].source!=start[0].source and ui.draft[1]==start[1],"move only generator")
	ui.output.item_selected.emit(1)
	check(not ui.rotate.visible and ui.rows.get_child(0).text.contains("Lamp") and ui.device_help.text.contains("Lamp"),"connection summary")
	ui.remove_button.pressed.emit()
	check(ui.draft.size()==1 and ui.undo_button.visible,"remove")
	ui.undo_button.pressed.emit()
	check(ui.draft.size()==2 and ui.draft[0].effect=="lamp" and ui.draft[1]==start[1],"undo restores order")
	app.request_editor_close()
	check(app.discard_dialog.visible,"draft guarded")
	app.discard_dialog.hide()
	app.discard_dialog.confirmed.emit()
	p.event_buttons.ridge.pressed.emit()
	ui=p.event_panel
	ui.generator_button.pressed.emit()
	ui.quick_button.pressed.emit()
	ui.switch_button.pressed.emit()
	ui.play_button.pressed.emit()
	await wait_mode(app,5)
	check(app.game_mode==5 and app.ridge.world_events.devices.items.size()==2,"direct launch")
	var run_before:Node=app.ridge
	press(app,KEY_F3)
	p=app.rules_panel
	await settle()
	check(p.event_buttons.ridge.is_visible_in_tree() and p.event_buttons.ridge.text.contains("(2)"),"events visible mid-run")
	p.event_buttons.ridge.pressed.emit()
	await settle()
	check(app.mode_confirmation.visible and app.pending_events,"confirm before ending")
	app.mode_confirmation.get_cancel_button().pressed.emit()
	await settle()
	check(not app.pending_events and app.ridge==run_before and app.rules_panel==p,"cancel keeps run intact")
	p.event_buttons.ridge.pressed.emit()
	await settle()
	app.mode_confirmation.get_ok_button().pressed.emit()
	await wait_mode(app,0)
	ui=app.rules_panel.event_panel
	check(ui!=null and ui.mode=="ridge" and ui.draft==app.mode_rules.ridge.events,"reopen selected events")
	await settle()
	check(ui.list_page.visible and ui.zone_page.visible and ui.play_button.text=="Play" and not ui.has_changes(),"no spurious edits")
	ui.rows.get_child(1).pressed.emit()
	check(ui.driver.selected==1 and ui.output.selected==1,"select by name")
	ui.remove_button.pressed.emit()
	ui.remove_button.pressed.emit()
	check(ui.draft.is_empty() and not ui.play_button.disabled and ui.undo_button.visible,"removing last item is valid")
	ui.accept_button.pressed.emit()
	check(not app.rules_panel.draft.ridge.has("events") and app.mode_rules.ridge.events.size()==2,"Done stays a draft")
	app.queue_free()
	await create_timer(.4).timeout
	print("R85 EVENTS UI: %d errors / %d checks"%[errors,checks])
	quit(0 if errors==0 else 1)
