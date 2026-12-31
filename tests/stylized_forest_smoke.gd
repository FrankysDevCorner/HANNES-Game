extends SceneTree
var errors: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(condition: bool,label: String) -> void:
	if not condition:
		errors.append(label)
		push_error(label)
func trunk_positions(world: Node3D) -> Array:
	var result := []
	for sector in world.get_node("Vegetation").get_children():
		var body:=sector.get_node_or_null("TrunkCollisions")
		if body!=null:
			for col in body.get_children():
				result.append(col.position)
	return result
func horizontal_positions(points:Array) -> Array:
	var result:=[]
	for p in points: result.append(Vector2(p.x,p.z))
	return result
func validate(world: Node3D) -> void:
	var vegetation=world.get_node("Vegetation")
	check(vegetation.get_meta("tree_count")==66,"66 trees")
	check(vegetation.get_meta("vegetation_profile")=="stylized","stylized profile")
	check(world.get_meta("bundled_assets",false),"model notice flag")
	var triangles:=0
	var colored:=0
	for sector in vegetation.get_children():
		var model:=sector.get_node_or_null("StylizedPines") as MeshInstance3D
		check(model!=null,"batched model")
		if model==null: continue
		var mesh:=model.mesh
		check(model.owner==world and mesh!=null,"editable mesh")
		triangles+=int(mesh.get_faces().size()/3)
		for i in mesh.get_surface_count():
			var m:=mesh.surface_get_material(i) as StandardMaterial3D
			var arrays:=mesh.surface_get_arrays(i)
			var colors=arrays[Mesh.ARRAY_COLOR]
			check(colors!=null and colors.size()==arrays[Mesh.ARRAY_VERTEX].size(),"preserved vertex colors")
			if m!=null and m.vertex_color_use_as_albedo and colors!=null:
				colored+=1
				check(colors[0]!=colors[colors.size()-1],"distinct foliage and trunk")
	check(colored>0,"Ember Vale vertex material")
	check(triangles==66*100,"expected tree geometry")
	check(trunk_positions(world).size()==66,"preserved colliders")
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await process_frame
		validate(world)
		print("STYLIZED FOREST STANDALONE: ",errors.size()," errors")
		quit(0 if errors.is_empty() else 1)
		return
	if args.size()!=2: quit(1);return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.asset_choices.path="user://r17-smoke-forest.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	var old_data:Dictionary=app.importer.read_bytes(bytes,"legacy.zip")
	app.asset_choices.write(app.asset_choices.key_for(old_data),{})
	check(await app.import_studio_world(bytes),"vegetation world import")
	if app.current_world==null: quit(1); return
	var original:=trunk_positions(app.current_world)
	check(original.size()==66,"original position count")
	app.open_asset_panel()
	check(app.asset_panel!=null and app.asset_panel.profile_picker.visible and app.asset_panel.dock.visible and app.asset_panel.vegetation_mode and app.asset_panel.markers.is_empty(),"vegetation-only UI")
	app.asset_panel.select_profile(1)
	check(app.asset_panel.profile=="stylized","forest selection")
	var start:=Time.get_ticks_msec()
	check(await app.apply_asset_choices({},"stylized"),"apply forest")
	print("STYLIZED rebuild ms: ",Time.get_ticks_msec()-start)
	validate(app.current_world)
	check(horizontal_positions(original)==horizontal_positions(trunk_positions(app.current_world)),"same deterministic horizontal tree layout; model-specific grounding")
	check(app.save_project(args[1]),"forest project export")
	check(await app.import_studio_world(bytes),"reload same world")
	validate(app.current_world)
	check(app.forest_profile=="stylized","local forest preference")
	check(await app.apply_asset_choices({},"original"),"switch back")
	check(app.current_world.get_node("Vegetation").get_meta("vegetation_profile","original")=="original","default restored")
	check(original==trunk_positions(app.current_world),"default positions restored")
	DirAccess.remove_absolute(app.asset_choices.path)
	print("STYLIZED FOREST: ",errors.size()," errors")
	quit(0 if errors.is_empty() else 1)
