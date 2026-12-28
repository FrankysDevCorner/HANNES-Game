extends SceneTree
## Optional stress test: accepts path to a Studio 2048², 8×8 export, geometry capped at 1024² cells.
const Importer = preload("res://scripts/world_importer.gd")
const Builder = preload("res://scripts/glb_builder.gd")
func _initialize():
	call_deferred("run")
func run():
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		push_error("Pass a GLB path.")
		quit(1)
		return
	var started := Time.get_ticks_msec()
	var importer := Importer.new()
	var data := importer.read_path(args[0])
	if data.is_empty():
		push_error(importer.error)
		quit(1)
		return
	var validated := Time.get_ticks_msec()
	var builder := Builder.new()
	var world := builder.prepare(data)
	if world==null:
		push_error(builder.error)
		quit(1)
		return
	var built := Time.get_ticks_msec()
	root.add_child(world)
	await physics_frame
	await physics_frame
	if not builder.complete():
		push_error(builder.error)
		quit(1)
		return
	for i in 45:
		await physics_frame
	var count := 0
	var meshes := world.get_node("Terrain").get_children()
	for chunk in meshes:
		count += int(chunk.get_node("Mesh").mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3)
	var checks := [meshes.size()==64,count==2_097_152,world.get_node("Player").is_on_floor(),is_equal_approx(builder.bounds.size.x,400)]
	print("Native validation %d ms; GLB decode + geometry/collision creation %d ms."%[validated-started,built-validated])
	print("GLB LARGE SUMMARY %d/%d passed; %d meshes, %d triangles."%[checks.count(true),checks.size(),meshes.size(),count])
	quit(0 if checks.count(true)==checks.size() else 1)
