extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size=Vector2i(1280,720)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])): quit(1);return
	if not await app.select_game_mode(2): quit(1);return
	await process_frame
	await process_frame
	var mode:Node=app.action
	var vp:=root.get_visible_rect()
	var errors:=0
	var earlier: Array[Rect2]=[]
	for control in [app.rules_button,mode.objective_label,mode.direction_label,mode.health_label,mode.health_bar,mode.ammo_label,mode.ammo_hint,mode.crosshair]:
		var rect:Rect2=control.get_global_rect()
		print(control.name," ",rect)
		if not vp.encloses(rect): errors+=1
		for previous in earlier:
			if rect.intersects(previous): errors+=1
		earlier.append(rect)
	var center:Vector2=mode.crosshair.get_global_rect().get_center()
	var weapon:Vector2=mode.eyes.unproject_position(mode.weapon.global_position)
	print("Viewport ",vp," crosshair ",center," weapon anchor ",weapon)
	if center.distance_to(vp.get_center())>1 or not vp.has_point(weapon): errors+=1
	print("ACTION HUD GEOMETRY: ",errors," errors")
	quit(errors)
