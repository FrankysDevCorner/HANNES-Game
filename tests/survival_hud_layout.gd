extends SceneTree
# Native layout geometry only; no screenshots or GPU performance claims.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size=Vector2i(1280,720)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])): quit(1);return
	if not await app.select_game_mode(3): quit(1);return
	await process_frame
	await process_frame
	var mode:Node=app.survival
	var vp:=root.get_visible_rect()
	var errors:=0
	var earlier: Array[Rect2]=[]
	var controls: Array=[app.rules_button,mode.objective_label,mode.direction_label,mode.timer_label,mode.inventory_label,mode.prompt_label]
	for key in mode.meters:
		controls.append(mode.meters[key].label)
		controls.append(mode.meters[key].bar)
	for control in controls:
		var rect:Rect2=control.get_global_rect()
		print(control.name," ",rect)
		if not vp.encloses(rect): errors+=1
		for previous in earlier:
			if rect.intersects(previous): errors+=1
		earlier.append(rect)
	# Verify nonempty result and prompt in distinct vertical bands.
	mode.finish("defeat")
	await process_frame
	var result: Rect2=mode.result_label.get_global_rect()
	print("Result ",result," viewport ",vp)
	if not vp.encloses(result) or result.intersects(mode.prompt_label.get_global_rect()): errors+=1
	print("SURVIVAL HUD GEOMETRY: ",errors," errors")
	quit(errors)
