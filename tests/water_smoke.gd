extends SceneTree
const Importer = preload("res://scripts/world_importer.gd")
const Builder = preload("res://scripts/world_builder.gd")
const Exporter = preload("res://scripts/project_exporter.gd")
const GLBBuilder = preload("res://scripts/glb_builder.gd")
var passed := 0
var failed := 0
func _initialize() -> void:
	call_deferred("run")
func check(condition: bool,label: String) -> void:
	if condition:
		passed+=1
		print("PASS ",label)
	else:
		failed+=1
		push_error("FAIL "+label)
func visual_only(n: Node) -> bool:
	if n.get_script()!=null or n is CollisionObject3D:
		return false
	for c in n.get_children():
		if not visual_only(c):
			return false
	return true
func run() -> void:
	var importer := Importer.new()
	var builder := Builder.new()
	var glb_builder := GLBBuilder.new()
	var old := importer.read_path("res://fixtures/studio-world.zip")
	check(not old.is_empty() and old.rivers.is_empty() and not old.has("water_level"),"Previous ZIP imports without invented water")
	var data := importer.read_path("res://fixtures/studio-water.zip")
	check(not data.is_empty() and data.rivers.size()==1 and data.has("water_level"),"Real Studio Water ZIP validated")
	if data.is_empty():
		quit(1)
		return
	var candidate := glb_builder.prepare(data)
	check(candidate!=null,"Real Studio water GLB decoded")
	if candidate==null:
		quit(1)
		return
	root.add_child(candidate)
	await physics_frame
	await physics_frame
	check(glb_builder.complete(),"Water world completed against actual GLB terrain")
	var water := candidate.get_node_or_null("Water")
	check(water!=null and water.get_child_count()==2,"River ribbon and horizontal surface generated")
	if water!=null:
		check(visual_only(water),"Water scene is collision-free and script-free")
		var river: MeshInstance3D = water.get_node_or_null("River_01")
		check(river!=null and river.mesh is ArrayMesh,"River is an editable native mesh")
		if river!=null:
			var arrays := river.mesh.surface_get_arrays(0)
			check(arrays[Mesh.ARRAY_INDEX].size()>6,"River ribbon has multiple connected triangles")
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bounded := true
			for v in vertices:
				bounded=bounded and v.is_finite() and absf(v.x)<=50.001 and absf(v.z)<=50.001
			check(bounded,"River vertices stay within original terrain footprint")
		else:
			check(false,"River triangles")
			check(false,"River bounded")
		var plane: MeshInstance3D = water.get_node("WaterLevel")
		check(is_equal_approx(plane.position.y,float(data.water_level)) and plane.mesh.size.is_equal_approx(Vector2(100,100)),"Water level matches exported GLB elevation and bounds")
		var packed := PackedScene.new()
		check(packed.pack(candidate)==OK,"Native water world packs into scene")
		var copy:=packed.instantiate()
		check(copy.has_node("Water/River_01") and visual_only(copy.get_node("Water")),"Packed world preserves static water without scripts")
		copy.free()
		var exporter := Exporter.new()
		var path := "user://Studio-Water-R4.zip"
		check(exporter.export_project(packed,path),"Water world exported as independent Godot project")
		print("WATER EXPORT ",ProjectSettings.globalize_path(path))
	else:
		for i in 8:
			check(false,"Missing water nodes")
	candidate.free()
	await physics_frame
	var bad:=data.duplicate(true)
	bad.rivers[0].points[0]=[2,0]
	check(importer.features(bad).is_empty(),"Reject unsafe river point")
	bad=data.duplicate(true)
	bad.rivers[0].depth=-1
	check(importer.features(bad).is_empty(),"Reject negative river depth")
	bad=data.duplicate(true)
	bad.water_level="sea"
	check(importer.features(bad).is_empty(),"Reject invalid horizontal water level")
	var raster := importer.read_path("res://fixtures/valley.zip")
	var legacy := builder.build(raster)
	check(not legacy.has_node("Water"),"Legacy worlds show no invented water")
	legacy.free()
	raster.water_level=3.0
	var lake := builder.build(raster)
	check(lake.has_node("Water/WaterLevel") and visual_only(lake.get_node("Water")),"Optional raster water plane is visual only")
	lake.free()
	print("WATER SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
