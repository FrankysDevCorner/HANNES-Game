extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var scene := load("res://world.scn") as PackedScene
	if scene==null:
		quit(1)
		return
	var world := scene.instantiate()
	root.add_child(world)
	for i in 45:
		await physics_frame
	var river: MeshInstance3D = world.get_node("Water/River_01")
	var plane: MeshInstance3D = world.get_node("Water/WaterLevel")
	var player: CharacterBody3D = world.get_node("Player")
	var checks := [
		river.mesh is ArrayMesh,
		river.mesh.surface_get_material(0) is StandardMaterial3D,
		plane.mesh is PlaneMesh,
		is_equal_approx(plane.position.y,-16.0),
		river.get_script()==null and plane.get_script()==null and river.get_child_count()==0 and plane.get_child_count()==0,
		not FileAccess.file_exists("res://scripts/water_asset.gd"),
		player.is_on_floor()
	]
	var n := checks.count(true)
	print("WATER STANDALONE SUMMARY %d/%d passed"%[n,checks.size()])
	quit(0 if n==checks.size() else 1)
