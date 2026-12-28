extends SceneTree
const Importer = preload("res://scripts/world_importer.gd")
const Builder = preload("res://scripts/world_builder.gd")
const Exporter = preload("res://scripts/project_exporter.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ",label)
	else:
		failed += 1
		push_error("FAIL "+label)

func run() -> void:
	var importer := Importer.new()
	var builder := Builder.new()
	var exporter := Exporter.new()
	var data_a := importer.read_path("res://fixtures/valley.zip")
	var data_b := importer.read_path("res://fixtures/highland.zip")
	check(not data_a.is_empty(),"Valley ZIP imports")
	check(not data_b.is_empty(),"Highland ZIP imports")
	if data_a.is_empty() or data_b.is_empty():
		quit(1)
		return
	check(data_a.samples.size() == 65536,"Exact Float32 sample count")
	check(data_a.samples != data_b.samples,"Landscapes differ")
	check(data_a.terrain.size_x != data_b.terrain.size_x,"Physical world dimensions differ")
	var studio := importer.read_path("res://fixtures/studio-node.zip")
	check(not studio.is_empty(),"Actual HANNES 1.9.4 typed node ZIP imports")
	if not studio.is_empty():
		check(studio.samples.size() == 65536,"Studio raw samples")
		check(absf(studio.samples[0]-.4)<.00001,"Studio float precision")
	var png := importer.read_path("res://fixtures/precision.png")
	check(not png.is_empty(),"16-bit grayscale PNG imports")
	if not png.is_empty():
		var exact := true
		for i in 40:
			exact = exact and absf(png.samples[i] - (1234+i*1279)/65535.0)<0.000001
		check(exact,"PNG16 preserves all samples across five PNG filters")
	check(importer.read_bytes(PackedByteArray([1,2,3]),"invalid.zip").is_empty(),"Reject invalid ZIP")
	var bad := data_a.duplicate(true)
	bad.version = 2
	check(importer.parse_manifest(bad,data_a.samples.to_byte_array()).is_empty(),"Reject unknown world format")
	bad = data_a.duplicate(true)
	bad.terrain.width = 2048
	check(importer.parse_manifest(bad,data_a.samples.to_byte_array()).is_empty(),"Reject oversized resolution")
	check(importer.parse_manifest(data_a,PackedByteArray([0])).is_empty(),"Reject truncation")
	bad = data_a.duplicate(true)
	bad.bridges[0].a = [2,0]
	check(importer.parse_manifest(bad,data_a.samples.to_byte_array()).is_empty(),"Reject invalid anchor")
	var nan: PackedFloat32Array = data_a.samples.duplicate()
	nan[0] = NAN
	check(importer.parse_manifest(data_a,nan.to_byte_array()).is_empty(),"Reject nonfinite terrain")
	check(FileAccess.get_file_as_string("res://scripts/walker.gd") == FileAccess.get_file_as_string("res://templates/walker.gd.txt"),"Export walker source matches runtime")
	for data in [data_a,data_b]:
		var world := builder.build(data)
		var packed := PackedScene.new()
		check(packed.pack(world)==OK,"%s scene packed" % data.name)
		check(world.get_node("Terrain").get_child_count()==16,"%s sixteen chunks" % data.name)
		check(world.get_node("Buildings").get_child_count()==2,"%s two buildings (%s)" % [data.name,str(builder.warnings)])
		check(world.get_node("Bridges").get_child_count()==1,"%s bridge (%s)" % [data.name,str(builder.warnings)])
		root.add_child(world)
		for frame in 40:
			await physics_frame
		var player: CharacterBody3D = world.get_node("Player")
		check(player.is_on_floor(),"%s player supported by terrain collision" % data.name)
		var space := world.get_world_3d().direct_space_state
		var bridge: Node3D = world.get_node_or_null("Bridges/Bridge_01")
		if bridge != null:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(bridge.global_position+Vector3.UP*15,bridge.global_position-Vector3.UP*15))
			check(not hit.is_empty() and str(hit.collider.get_path()).contains("Deck"),"%s bridge deck collision" % data.name)
			# Walk across deck with real physics; no input emulation required for collision test.
			player.enabled = false
			var start: Vector3 = bridge.to_global(Vector3(0,1.0,-(bridge.get_node("Deck").mesh.size.z*.5-.5)))
			player.global_position = start
			player.velocity = Vector3.ZERO
			for i in 60:
				await physics_frame
				player.velocity.y -= 9.8/60
				player.move_and_slide()
			check(player.is_on_floor(),"%s player stands on bridge" % data.name)
			var direction: Vector3 = bridge.global_basis.z
			var distance: float = bridge.get_node("Deck").mesh.size.z-1.0
			for i in ceili(distance/4*60):
				await physics_frame
				player.velocity = direction*4.0+Vector3.DOWN*.3
				player.move_and_slide()
			check(player.global_position.distance_to(bridge.to_global(Vector3(0,.9,bridge.get_node("Deck").mesh.size.z*.5-.5)))<2.0,"%s bridge traversal" % data.name)
		var output := "user://"+str(data.name).replace(" ","-")+".zip"
		check(exporter.export_project(packed,output),"%s standalone project ZIP (%s)" % [data.name,exporter.error])
		var z := ZIPReader.new()
		check(z.open(output)==OK,"%s export opens" % data.name)
		check(z.get_files().has("world.scn") and z.get_files().has("project.godot") and z.get_files().has("scripts/walker.gd"),"%s complete project contents" % data.name)
		z.close()
		print("EXPORT ",ProjectSettings.globalize_path(output))
		root.remove_child(world)
		world.free()
		await physics_frame
	print("SUMMARY %d/%d passed" % [passed,passed+failed])
	quit(0 if failed==0 else 1)
