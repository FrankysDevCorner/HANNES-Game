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
	var a: MeshInstance3D = world.get_node("Water/WaterBody_01")
	var b: MeshInstance3D = world.get_node("Water/WaterBody_02")
	var river: MeshInstance3D = world.get_node("Water/River_01")
	var player: CharacterBody3D = world.get_node("Player")
	var checks := [
		a.mesh is ArrayMesh and b.mesh is ArrayMesh,
		absf(a.position.y-b.position.y)>4,
		a.mesh.surface_get_material(0) is StandardMaterial3D and b.mesh.surface_get_material(0) is StandardMaterial3D,
		river.mesh is ArrayMesh,
		a.get_script()==null and b.get_script()==null and a.get_child_count()==0 and b.get_child_count()==0,
		not FileAccess.file_exists("res://scripts/water_asset.gd"),
		player.is_on_floor()
	]
	var n := checks.count(true)
	print("LAKES STANDALONE SUMMARY %d/%d passed"%[n,checks.size()])
	quit(0 if n==checks.size() else 1)
