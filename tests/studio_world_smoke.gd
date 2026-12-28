extends SceneTree
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,label: String) -> void:
	if condition:
		passed += 1
		print("PASS ",label)
	else:
		failed += 1
		push_error("FAIL "+label)

func static_only(node: Node) -> bool:
	if node.get_script() != null or node is Area3D or (node is PhysicsBody3D and not node is StaticBody3D):
		return false
	for child in node.get_children():
		if not static_only(child):
			return false
	return true

func run() -> void:
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	var data: Dictionary = app.importer.read_path("res://fixtures/studio-world.zip")
	check(not data.is_empty(),"Actual HANNES Studio World Export ZIP opens")
	if data.is_empty():
		quit(1)
		return
	await app.accept_world(data)
	var world: Node3D = app.current_world
	check(world.get_meta("geometry","")=="glb" and world.get_node("Terrain").get_child_count()==64,"Imported 64 original chunks")
	check(world.get_node("Buildings").get_child_count()==2,"Imported two authored buildings")
	check(world.get_node("Bridges").get_child_count()==1,"Imported authored bridge")
	check(static_only(world.get_node("Buildings")),"Imported buildings contain no scripts, areas or dynamic bodies")
	app.play()
	check(world.get_node("Player").enabled,"Imported world starts playing")
	for frame in 45:
		await physics_frame
	check(world.get_node("Player").is_on_floor(),"Player supported in actual Studio world")
	var clone: Node3D = app.snapshot.instantiate()
	check(static_only(clone.get_node("Buildings")),"Snapshot preserves static building geometry")
	clone.free()
	print("STUDIO WORLD SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
