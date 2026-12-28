extends SceneTree
const Importer = preload("res://scripts/world_importer.gd")
const Builder = preload("res://scripts/glb_builder.gd")
const Exporter = preload("res://scripts/project_exporter.gd")
var passed := 0
var failed := 0
func _initialize() -> void:
	call_deferred("run")
func check(v: bool,label: String) -> void:
	if v:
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
	var old := importer.read_path("res://fixtures/studio-water.zip")
	check(not old.is_empty() and old.water_bodies.is_empty(),"R4 worlds remain valid")
	var data := importer.read_path("res://fixtures/studio-lakes.zip")
	check(not data.is_empty() and data.water_bodies.size()==2 and data.rivers.size()==1,"Actual Studio ZIP has two lakes and a river")
	if data.is_empty():
		quit(1)
		return
	var candidate := builder.prepare(data)
	check(candidate!=null,"Actual Studio GLB prepared")
	if candidate==null:
		quit(1)
		return
	root.add_child(candidate)
	await physics_frame
	await physics_frame
	check(builder.complete(),"World completes with independent lakes")
	check(candidate.get_node("Terrain").get_child_count()==64,"All original chunks retained")
	var water := candidate.get_node_or_null("Water")
	check(water!=null and water.get_child_count()==3,"Two lake meshes and river coexist")
	if water==null:
		quit(1)
		return
	var a := water.get_node_or_null("WaterBody_01") as MeshInstance3D
	var b := water.get_node_or_null("WaterBody_02") as MeshInstance3D
	check(a!=null and b!=null and a.mesh is ArrayMesh and b.mesh is ArrayMesh,"Separate editable ArrayMeshes")
	if a==null or b==null:
		quit(1)
		return
	check(absf(a.position.y-b.position.y)>4,"Individual lake elevations differ")
	check(is_equal_approx(a.position.y,float(data.water_bodies[0].level)) and is_equal_approx(b.position.y,float(data.water_bodies[1].level)),"Lake elevations match manifest")
	var horizontal := true
	for body in [a,b]:
		for v in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			horizontal=horizontal and v.is_finite() and is_zero_approx(v.y) and absf(v.x)<=50.001 and absf(v.z)<=50.001
	check(horizontal,"Lake surfaces are horizontal, finite and contained")
	check(visual_only(water),"All water is script-free and collision-free")
	var packed := PackedScene.new()
	check(packed.pack(candidate)==OK,"Native world packs")
	var clone := packed.instantiate()
	check(clone.has_node("Water/WaterBody_02") and visual_only(clone.get_node("Water")),"Packed scene preserves lake meshes")
	clone.free()
	var exporter := Exporter.new()
	var path := "user://Studio-Lakes-R5.zip"
	check(exporter.export_project(packed,path),"Independent Game export contains lakes")
	print("LAKES EXPORT ",ProjectSettings.globalize_path(path))
	candidate.free()
	await physics_frame
	var bad:=data.duplicate(true)
	bad.water_bodies[0].rects[0]=[0.8,0.2,0.1,0.5]
	check(importer.features(bad).is_empty(),"Reject reversed rectangle")
	bad=data.duplicate(true)
	bad.water_bodies[0].rects[0]=[0.1,0.2,1.1,0.5]
	check(importer.features(bad).is_empty(),"Reject out-of-bounds rectangle")
	bad=data.duplicate(true)
	bad.water_bodies[0].level="lake"
	check(importer.features(bad).is_empty(),"Reject nonnumeric elevation")
	bad=data.duplicate(true)
	bad.water_bodies[0].rects=[]
	check(importer.features(bad).is_empty(),"Reject empty lake geometry")
	bad=data.duplicate(true)
	bad.water_bodies=[]
	for i in 33:
		bad.water_bodies.append(data.water_bodies[0])
	check(importer.features(bad).is_empty(),"Reject excessive lake count")
	bad=data.duplicate(true)
	bad.water_bodies[0].rects=[]
	for i in 16385:
		bad.water_bodies[0].rects.append([0.1,0.2,0.3,0.4])
	check(importer.features(bad).is_empty(),"Reject excessive lake geometry")
	print("LAKES SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
