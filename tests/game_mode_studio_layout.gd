extends SceneTree
# Geometry-only verification in native headless Godot.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size=Vector2i(1280,720)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])): quit(1);return
	await process_frame
	var errors:=0
	var earlier:Array[Rect2]=[]
	for control in [app.asset_button,app.rules_button,app.environment_button,app.audio_button,app.resume_button]:
		var rect: Rect2=control.get_global_rect()
		print(control.name," ",rect)
		for previous in earlier:
			if rect.intersects(previous): errors+=1
		earlier.append(rect)
		if not root.get_visible_rect().encloses(rect): errors+=1
	app.open_rules_panel()
	var panel: Control=app.rules_panel
	await process_frame
	await process_frame
	var bounds: Rect2=panel.get_global_rect()
	print("Panel ",bounds," tabs ",panel.tabs.get_global_rect())
	for index in 4:
		panel.tabs.current_tab=index
		await process_frame
		await process_frame
		var mode: String=["horror","action","survival","exploration"][index]
		var rects: Array[Rect2]=[]
		for id in panel.fields[mode]:
			var control: Control=panel.fields[mode][id]
			var rect: Rect2=control.get_global_rect()
			print(mode,"/",id," ",rect)
			if not bounds.encloses(rect) or not panel.tabs.get_global_rect().encloses(rect): errors+=1
			for r in rects:
				if r.intersects(rect): errors+=1
			rects.append(rect)
	for control in [panel.reset_button,panel.cancel_button,panel.apply_button,panel.play_button,panel.message]:
		if not bounds.encloses(control.get_global_rect()): errors+=1
	print("MODE STUDIO GEOMETRY: ",errors," errors")
	quit(errors)
