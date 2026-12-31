extends SceneTree
# Layout sweep at logical resolution, including lower than the normal canvas.
const Rules=preload("res://scripts/game_rules.gd")
var errors:=0
func _initialize()->void: call_deferred("run")
func settle()->void:
	for frame in 5: await process_frame

func verify(items:Array,bounds:Rect2,context:String)->void:
	var seen:Array[Rect2]=[]
	for control in items:
		var rect:Rect2=control.get_global_rect()
		if not control.is_visible_in_tree() or not bounds.encloses(rect):
			push_error(context+" "+str(control.name)+" outside "+str(bounds)+" at "+str(rect))
			errors+=1
		for previous in seen:
			if rect.intersects(previous):
				push_error(context+" overlap "+str(rect)+" / "+str(previous))
				errors+=1
		seen.append(rect)

func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,720)
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])):
		quit(1)
		return
	await settle()
	verify([app.rules_button,app.tools_button,app.resume_button],root.get_visible_rect(),"Free Play")
	app.open_rules_panel()
	var panel:Control=app.rules_panel
	panel.fuse_toggle.button_pressed=true
	panel.antenna_toggle.button_pressed=true
	for size in [Vector2i(1280,720),Vector2i(1024,576)]:
		root.size=size
		await settle()
		print("Checking ",root.get_visible_rect())
		for i in Rules.MODE_IDS.size():
			var mode:String=Rules.MODE_IDS[i]
			panel.tabs.current_tab=i
			await settle()
			var scroll:ScrollContainer=panel.tabs.get_tab_control(i)
			var basic:Array=[panel.goal_labels[mode],panel.atmosphere_buttons[mode],panel.atmosphere_pickers[mode],panel.designer_buttons[mode],panel.anchor_buttons[mode],panel.more_buttons[mode]]
			match mode:
				"horror": basic.append_array([panel.swap_goals,panel.fuse_toggle,panel.antenna_toggle,panel.hold_picker,panel.return_toggle])
				"action": basic.append(panel.behavior)
				"ridge": basic.append(panel.ending_picker)
			for id in panel.fields[mode]:
				if panel.fields[mode][id].is_visible_in_tree():
					basic.append(panel.fields[mode][id])
			verify(basic,scroll.get_global_rect(),mode+" basic")
			panel.more_buttons[mode].button_pressed=true
			await settle()
			var extra:Array=[]
			for id in panel.EXTRA_FIELDS[mode]: extra.append(panel.fields[mode][id])
			verify(extra,scroll.get_global_rect(),mode+" expanded")
			verify([panel.reset_button,panel.cancel_button,panel.apply_button,panel.play_button,panel.message,panel.tabs],panel.get_global_rect(),mode+" footer")
			verify([panel],root.get_visible_rect(),mode+" panel")
			panel.more_buttons[mode].button_pressed=false
			await settle()
	print("MODE STUDIO GEOMETRY: ",errors," errors")
	quit(errors)
