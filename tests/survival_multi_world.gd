extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var failures:=0
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://survival-fixture-test.cfg"
	for path in OS.get_cmdline_user_args():
		if not await app.import_studio_world(FileAccess.get_file_as_bytes(path)):
			push_error("Import failed: "+path);failures+=1;continue
		if await app.select_game_mode(3):
			print(path.get_file(),": expedition with ",app.survival.pickups.size()," supplies, ",app.survival.positions.size()," reachable graph points")
			if app.survival.pickups.size()!=11: failures+=1
			await app.select_game_mode(0)
		else:
			print(path.get_file(),": unsuitable ground; ",app.status.text)
			if app.game_mode!=0 or not is_instance_valid(app.current_world): failures+=1
	print("SURVIVAL MULTI-WORLD: ",failures," errors")
	quit(failures)
