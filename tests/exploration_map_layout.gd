extends SceneTree
# Native geometry inspection of complete map panel; not a GPU screenshot.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size=Vector2i(1280,720)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])): quit(1);return
	if not await app.select_game_mode(4): quit(1);return
	var mode:Node=app.exploration
	mode.set_map_open(true)
	await process_frame
	await process_frame
	var panel: Rect2=mode.map_panel.get_global_rect()
	var errors:=0
	var earlier:Array[Rect2]=[]
	for control in mode.map_panel.get_children():
		if not control is Control: continue
		var rect: Rect2=control.get_global_rect()
		print(control.name," ",rect)
		if not panel.encloses(rect): errors+=1
		for previous in earlier:
			if rect.intersects(previous): errors+=1
		earlier.append(rect)
	print("EXPLORATION MAP LAYOUT: ",errors," errors")
	quit(errors)
