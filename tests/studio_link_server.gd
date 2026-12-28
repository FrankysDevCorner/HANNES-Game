extends SceneTree
# Test-only service for the cross-language Studio Node/WebSocket integration.
# Production Game NEVER logs the pairing code.
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	var harness = preload("res://tests/studio_link_harness.gd").new()
	harness.app = app
	root.add_child(harness)
	var link = harness.link
	link.start()
	if not link.active():
		push_error(link.error)
		quit(1)
		return
	print("TEST PAIRING CODE ",link.session_code)
	var until := Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<until:
		if app.world_title=="R8 Play World integration" and app.current_world.get_node("Player").enabled and link.peer==null:
			var world: Node3D = app.current_world
			var trees: Node = world.get_node_or_null("Vegetation")
			var count: int = int(trees.get_meta("tree_count",0)) if trees!=null else 0
			var ok: bool = world.get_node("Terrain").get_child_count()==64 and count>0 and world.get_node("Player").enabled and app.snapshot!=null
			print("TEST DIRECT WORLD ",JSON.stringify({"chunks":world.get_node("Terrain").get_child_count(),"trees":count,"playing":app.current_world.get_node("Player").enabled,"ok":ok}))
			link.stop()
			quit(0 if ok else 1)
			return
		await process_frame
		OS.delay_msec(1)
	push_error("Direct Studio integration timed out")
	link.stop()
	quit(1)
