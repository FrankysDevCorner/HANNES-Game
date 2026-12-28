extends SceneTree
var passed := 0
var failed := 0
func _initialize():
	call_deferred("run")
func check(v: bool,label: String):
	if v:
		passed+=1
		print("PASS ",label)
	else:
		failed+=1
		push_error("FAIL "+label)
func run():
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.load_demo("glb-world")
	check(app.busy,"GLB import marks UI busy")
	check(not app.save_project("user://busy-export.zip") and app.find_children("*","Button",true,false).filter(func(button): return button.is_visible_in_tree() and (not button.get_window() is Window or button.get_window().visible)).is_empty(),"Busy player rejects export without exposing buttons")
	while app.busy:
		await process_frame
	check(app.world_title=="Chunked GLB Valley" and app.current_world.get_node("Terrain").get_child_count()==64,"GLB demo opens with 64 meshes")
	check(app.status.text.contains("64 preserved GLB meshes"),"UI reports actual mesh count")
	check(app.snapshot != null and not app.busy,"Snapshot ready for Studio export")
	var old: Node3D = app.current_world
	var old_id:int = old.get_instance_id()
	var raw := FileAccess.get_file_as_bytes("res://fixtures/steep.glb.bin")
	await app.accept_world(app.importer.read_bytes(raw,"steep.glb"))
	check(app.current_world.get_instance_id()==old_id and app.current_world.get_parent()==app,"Unwalkable GLB retains previous world")
	check(app.status.text.contains("No safe player spawn"),"Clear failure message")
	var single := FileAccess.get_file_as_bytes("res://fixtures/studio-1.glb.bin")
	await app.accept_world(app.importer.read_bytes(single,"single.glb"))
	check(app.world_title=="single" and app.current_world.get_node("Terrain").get_child_count()==1,"Direct single-mesh import switches world")
	check(app.current_world.get_node("Buildings").get_child_count()==0,"Direct GLB does not invent building pads")
	app.load_demo("valley")
	check(app.world_title=="River Valley" and app.current_world.get_node("Terrain").get_child_count()==16,"Switch back to raster world")
	print("GLB UI SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
