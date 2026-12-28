extends SceneTree
## Run in a freshly extracted standalone project, not in HANNES Game.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var packed := load("res://world.scn") as PackedScene
	if packed == null:
		push_error("Missing standalone scene")
		quit(1)
		return
	var world := packed.instantiate()
	root.add_child(world)
	for i in 45:
		await physics_frame
	var player: CharacterBody3D = world.get_node("Player")
	var checks := [
		ProjectSettings.get_setting("application/run/main_scene") == "res://world.scn",
		world.get_node("Terrain").get_child_count() == 16,
		world.get_node("Buildings").get_child_count() == 2,
		world.get_node("Bridges").get_child_count() == 1,
		player.get_script().resource_path == "res://scripts/walker.gd",
		player.is_on_floor(),
		player.get_node("FPSHUD").visible and player.get_node("FPSHUD/FPSLabel").text.ends_with(" FPS"),
		world.get_node("Sun") is DirectionalLight3D,
		world.get_node("Environment") is WorldEnvironment,
		not FileAccess.file_exists("res://scripts/world_builder.gd")
	]
	# Simulate actual motion in the standalone project's physical scene.
	player.enabled = false
	var start := player.global_position
	for i in 60:
		await physics_frame
		player.velocity = Vector3(0, -.5, -2)
		player.move_and_slide()
	checks.append(player.global_position.distance_to(start)>1)
	var count := checks.count(true)
	print("STANDALONE SUMMARY %d/%d passed" % [count,checks.size()])
	quit(0 if count==checks.size() else 1)
