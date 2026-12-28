extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var packed := load("res://world.scn") as PackedScene
	if packed==null:
		quit(1)
		return
	var world := packed.instantiate()
	root.add_child(world)
	for i in 45:
		await physics_frame
	var player: CharacterBody3D = world.get_node("Player")
	var meshes := world.get_node("Terrain").get_children()
	var tris := 0
	var textures := true
	var colliders := true
	var tex_pixels := true
	for chunk in meshes:
		var mesh: Mesh = chunk.get_node("Mesh").mesh
		var arrays := mesh.surface_get_arrays(0)
		tris += int(arrays[Mesh.ARRAY_INDEX].size()/3)
		var mat := mesh.surface_get_material(0) as StandardMaterial3D
		textures = textures and mat!=null and mat.albedo_texture!=null and mat.normal_texture!=null and mat.roughness_texture!=null
		if mat!=null and mat.albedo_texture!=null:
			var image := mat.albedo_texture.get_image()
			tex_pixels = tex_pixels and image!=null and image.get_width()==32 and image.get_height()==32 and absf(image.get_pixel(0,0).g-128.0/255)<.02
		else:
			tex_pixels = false
		colliders = colliders and chunk.get_node("Ground/Collision").shape is ConcavePolygonShape3D
	var checks := [
		ProjectSettings.get_setting("application/run/main_scene")=="res://world.scn",
		world.get_meta("geometry")=="glb",
		meshes.size()==64,
		tris==255*255*2,
		textures,
		tex_pixels,
		colliders,
		world.get_node("Buildings").get_child_count()==2,
		world.get_node("Bridges").get_child_count()==1,
		player.get_script().resource_path=="res://scripts/walker.gd",
		player.is_on_floor(),
		player.get_node("FPSHUD").visible and player.get_node("FPSHUD/FPSLabel").text.ends_with(" FPS"),
		not FileAccess.file_exists("res://scripts/glb_builder.gd")
	]
	player.enabled=false
	var start := player.global_position
	for i in 60:
		await physics_frame
		player.velocity=Vector3(0,-.5,-2)
		player.move_and_slide()
	checks.append(player.global_position.distance_to(start)>1)
	var n := checks.count(true)
	print("GLB STANDALONE SUMMARY %d/%d passed"%[n,checks.size()])
	quit(0 if n==checks.size() else 1)
