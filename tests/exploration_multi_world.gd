extends SceneTree
# Additional actual world import and non-square raster map smoke checks.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var failures:=0
	var seen: Dictionary={}
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://exploration-fixture-test.cfg"
	for path in OS.get_cmdline_user_args():
		if not await app.import_studio_world(FileAccess.get_file_as_bytes(path)):
			push_error("Import failed: "+path);failures+=1;continue
		if not await app.select_game_mode(4):
			push_error("Survey unavailable: "+path+" "+app.status.text);failures+=1;continue
		var mode: Node=app.exploration
		var fingerprint:=hash([mode.mission.map_pixels,mode.mission.map_size,mode.mission.map_min,mode.mission.map_max])
		print(path.get_file(),": ",mode.sites.size()," stations, ",mode.positions.size()," graph points, map ",mode.mission.map_size,", fingerprint ",fingerprint)
		if mode.sites.size()!=4 or seen.has(fingerprint): failures+=1
		seen[fingerprint]=true
		await app.select_game_mode(0)
	var rectangular:={"name":"Rectangular survey","terrain":{"width":2,"height":2,"size_x":96.0,"size_z":48.0,"height_scale":3.0,"height_offset":0.0},"samples":PackedFloat32Array([0,.4,.5,1.0]),"spawn":[.5,.5],"spawn_yaw":0,"buildings":[],"bridges":[]}
	if await app.accept_world(rectangular) and await app.select_game_mode(4):
		var mode: Node=app.exploration
		mode.set_map_open(true)
		await process_frame
		await process_frame
		var fit: Vector2=mode.map_texture.size
		var size: Vector2=mode.mission.map_size
		print("Rectangular raster ",size," -> texture ",fit)
		if not is_equal_approx(fit.x/fit.y,2.0) or size!=Vector2(96,48): failures+=1
		await app.select_game_mode(0)
	else:
		push_error("Rectangular raster survey failed");failures+=1
	print("EXPLORATION MULTI-WORLD: ",failures," errors")
	quit(failures)
