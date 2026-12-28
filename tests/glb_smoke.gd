extends SceneTree
const Importer = preload("res://scripts/world_importer.gd")
const GLBBuilder = preload("res://scripts/glb_builder.gd")
const Exporter = preload("res://scripts/project_exporter.gd")
var passed := 0
var failed := 0
func _initialize() -> void:
	call_deferred("run")
func check(v: bool,label: String) -> void:
	if v:
		passed += 1
		print("PASS ",label)
	else:
		failed += 1
		push_error("FAIL "+label)
func run() -> void:
	var importer := Importer.new()
	var builder := GLBBuilder.new()
	var exporter := Exporter.new()
	for grid in [1,2,4,8,16]:
		var data := importer.read_bytes(FileAccess.get_file_as_bytes("res://fixtures/studio-%d.glb.bin"%grid),"studio-%d.glb"%grid)
		check(not data.is_empty(),"Studio %d × %d GLB validated (%s)"%[grid,grid,importer.error])
		if data.is_empty():
			continue
		var candidate := builder.prepare(data)
		check(candidate!=null,"Studio %d × %d GLB decoded (%s)"%[grid,grid,builder.error])
		if candidate==null:
			continue
		root.add_child(candidate)
		await physics_frame
		await physics_frame
		check(builder.complete(),"Studio %d × %d safe spawn (%s)"%[grid,grid,builder.error])
		var chunks := candidate.get_node("Terrain")
		check(chunks.get_child_count()==grid*grid,"Studio %d × %d mesh count preserved"%[grid,grid])
		var tri_count := 0
		var textures := true
		var colliders := true
		var normals_uvs := true
		for chunk in chunks.get_children():
			var mesh: Mesh = chunk.get_node("Mesh").mesh
			var arrays := mesh.surface_get_arrays(0)
			tri_count += int(arrays[Mesh.ARRAY_INDEX].size()/3)
			var mat: Material = mesh.surface_get_material(0)
			textures = textures and mat is StandardMaterial3D and mat.albedo_texture!=null and mat.normal_texture!=null and mat.roughness_texture!=null
			normals_uvs = normals_uvs and arrays[Mesh.ARRAY_NORMAL].size()==arrays[Mesh.ARRAY_VERTEX].size() and arrays[Mesh.ARRAY_TEX_UV].size()==arrays[Mesh.ARRAY_VERTEX].size()
			colliders = colliders and chunk.get_node("Ground/Collision").shape is ConcavePolygonShape3D
		check(tri_count==64*64*2,"Studio %d × %d exact triangle count"%[grid,grid])
		check(textures,"Studio %d × %d embedded PBR textures"%[grid,grid])
		check(normals_uvs,"Studio %d × %d normals and UVs"%[grid,grid])
		check(colliders,"Studio %d × %d per-mesh collision"%[grid,grid])
		check(is_equal_approx(builder.bounds.size.x,200) and is_equal_approx(builder.bounds.size.z,200),"Studio %d × %d original scale"%[grid,grid])
		if candidate.has_node("Player"):
			for i in 45:
				await physics_frame
			check(candidate.get_node("Player").is_on_floor(),"Studio %d × %d player on mesh"%[grid,grid])
		root.remove_child(candidate)
		candidate.free()
		await physics_frame
	var data := importer.read_path("res://fixtures/glb-world.zip")
	check(not data.is_empty(),"Version 2 GLB world ZIP")
	if data.is_empty():
		quit(1)
		return
	var candidate := builder.prepare(data)
	check(candidate!=null,"GLB world built")
	if candidate==null:
		quit(1)
		return
	root.add_child(candidate)
	await physics_frame
	await physics_frame
	check(builder.complete(),"GLB world completes (%s)"%builder.error)
	check(candidate.get_node("Terrain").get_child_count()==64,"64 original chunks in authored world")
	check(candidate.get_node("Buildings").get_child_count()==2,"Two buildings on actual GLB terrain (%s)"%str(builder.warnings))
	check(candidate.get_node("Bridges").get_child_count()==1,"Bridge on actual GLB terrain (%s)"%str(builder.warnings))
	var packed := PackedScene.new()
	check(packed.pack(candidate)==OK,"Editable GLB scene packed")
	var path := "user://Chunked-GLB-Valley.zip"
	check(exporter.export_project(packed,path),"Standalone GLB project ZIP (%s)"%exporter.error)
	print("GLB EXPORT ",ProjectSettings.globalize_path(path))
	var bridge := candidate.get_node_or_null("Bridges/Bridge_01") as Node3D
	if bridge!=null:
		var player: CharacterBody3D = candidate.get_node("Player")
		player.enabled = false
		var length: float = bridge.get_node("Deck").mesh.size.z
		player.global_position = bridge.to_global(Vector3(0,1.0,-(length*.5-.5)))
		player.velocity = Vector3.ZERO
		for i in 60:
			await physics_frame
			player.velocity.y -= 9.8/60
			player.move_and_slide()
		check(player.is_on_floor(),"Player on GLB-world bridge")
		for i in ceili((length-1)/4*60):
			await physics_frame
			player.velocity = bridge.global_basis.z*4.0+Vector3.DOWN*.3
			player.move_and_slide()
		check(player.global_position.distance_to(bridge.to_global(Vector3(0,.9,length*.5-.5)))<2.0,"Player traverses GLB-world bridge")
	else:
		check(false,"Player on GLB-world bridge")
		check(false,"Player traverses GLB-world bridge")
	root.remove_child(candidate)
	candidate.free()
	var raw := FileAccess.get_file_as_bytes("res://fixtures/studio-1.glb.bin")
	check(importer.read_bytes(raw.slice(0,30),"broken.glb").is_empty(),"Reject truncated GLB")
	check(importer.read_bytes(raw,"broken.png").is_empty(),"Reject mismatched file extension")
	check(importer.parse_glb({"format":"hannes-game-world","version":1,"geometry":"glb"},raw).is_empty(),"Reject wrong GLB manifest version")
	print("GLB SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
