extends SceneTree
const Reader = preload("res://scripts/glb_reader.gd")
const Importer = preload("res://scripts/world_importer.gd")
const Builder = preload("res://scripts/glb_builder.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL "+label)

func run() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var archive := ZIPReader.new()
	if archive.open(path)!=OK:
		push_error("Cannot open fixture")
		quit(1)
		return
	var glb := archive.read_file("terrain.glb")
	archive.close()
	var reader := Reader.new()
	check(not reader.validate(glb), "Custom model texture budget remains unchanged")
	check(reader.validate(glb,true), "Terrain accepts 192 maps within the existing pixel budget")
	var importer := Importer.new()
	var data := importer.read_path(path)
	check(not data.is_empty(), "World ZIP passes import: "+importer.error)
	if data.is_empty():
		quit(1)
		return
	var builder := Builder.new()
	var world := builder.prepare(data)
	check(world!=null,"Godot decodes 64 chunks: "+builder.error)
	if world==null:
		quit(1)
		return
	root.add_child(world)
	await physics_frame
	await physics_frame
	check(builder.complete(),"Terrain retains playable spawn")
	var chunks := world.get_node("Terrain")
	check(chunks.get_child_count()==64,"All 64 chunks present")
	var textures := {}
	var valid := true
	var albedos: Array[Image] = []
	for chunk in chunks.get_children():
		var mesh: Mesh = chunk.get_node("Mesh").mesh
		var m := mesh.surface_get_material(0) as StandardMaterial3D
		if m==null or m.albedo_texture==null or m.normal_texture==null or m.roughness_texture==null:
			valid=false
			continue
		valid=valid and m.albedo_texture.get_width()==528 and m.albedo_texture.get_height()==528
		textures[m.albedo_texture.get_instance_id()]=true
		albedos.append(m.albedo_texture.get_image())
	check(valid and textures.size()==64,"64 independent padded 512px PBR materials")
	var seams := true
	if albedos.size()==64:
		for row in range(8):
			for col in range(7):
				var i := row*8+col
				for y in [8,128,256,519]:
					seams=seams and albedos[i].get_pixel(519,y).is_equal_approx(albedos[i+1].get_pixel(8,y))
		for row in range(7):
			for col in range(8):
				var i := row*8+col
				for x in [8,128,256,519]:
					seams=seams and albedos[i].get_pixel(x,519).is_equal_approx(albedos[i+8].get_pixel(x,8))
	else:
		seams=false
	check(seams,"Decoded adjacent texture core edges match")
	var snapshot := PackedScene.new()
	check(snapshot.pack(world)==OK,"Editable Godot scene packs successfully")
	var clone := snapshot.instantiate()
	var retained := 0
	for chunk in clone.get_node("Terrain").get_children():
		var m := chunk.get_node("Mesh").mesh.surface_get_material(0) as StandardMaterial3D
		if m!=null and m.albedo_texture!=null and m.albedo_texture.get_width()==528:
			retained+=1
	check(retained==64,"Packed scene preserves all chunk materials")
	clone.free()
	print("CHUNK TEXTURES: %d errors"%failures)
	quit(0 if failures==0 else 1)
