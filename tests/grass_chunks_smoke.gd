extends SceneTree
# Also copied into the independent export; no Game preload dependencies.
var errors:=0
var checks:=0

func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)

func fingerprint(world: Node3D) -> Array[String]:
	var result: Array[String]=[]
	for visual in world.get_node("Vegetation/Grass").find_children("*","GeometryInstance3D",true,false):
		if not visual.has_meta("scatter_instances"): continue
		for item in visual.get_meta("scatter_instances"):
			result.append(var_to_str([visual.get_meta("asset_id"),item]))
	result.sort()
	return result

func verify_batches(world: Node3D,divisions: int) -> int:
	var ground:=world.get_node("Terrain")
	var layer:=world.get_node("Vegetation/Grass")
	var seen:={}
	var models:={}
	var correct:=true
	var total:=0
	var batches:=0
	for cell in layer.get_children():
		var key: Vector3i=cell.get_meta("terrain_vegetation_cell",Vector3i(-1,0,0))
		if key.x<0 or key.x>=ground.get_child_count():
			correct=false
			continue
		var terrain: MeshInstance3D=ground.get_child(key.x).get_node("Mesh")
		var box:=terrain.transform*terrain.mesh.get_aabb()
		var rect:=Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))
		correct=correct and key.y>=0 and key.y<divisions and key.z>=0 and key.z<divisions and not seen.has(key)
		seen[key]=true
		for batch in cell.get_children():
			batches+=1
			if not batch is MultiMeshInstance3D:
				correct=false
				continue
			var items: Array=batch.get_meta("scatter_instances",[])
			var id: String=batch.get_meta("asset_id")
			correct=correct and not items.is_empty() and batch.source_mesh!=null and batch.multimesh!=null and batch.multimesh.mesh==batch.source_mesh and batch.multimesh.instance_count==items.size() and batch.multimesh.custom_aabb==batch.batch_bounds and batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if models.has(id): correct=correct and models[id]==batch.source_mesh
			else: models[id]=batch.source_mesh
			for i in items.size():
				var item: Dictionary=items[i]
				var p:Vector3=item.position
				var uv:Vector2=(Vector2(p.x,p.z)-rect.position)/rect.size
				correct=correct and rect.grow(.002).has_point(Vector2(p.x,p.z))
				correct=correct and clampi(floori(uv.x*divisions),0,divisions-1)==key.y and clampi(floori(uv.y*divisions),0,divisions-1)==key.z
				var fit:=Transform3D(Basis(Vector3.UP,float(item.yaw)).scaled(Vector3.ONE*float(item.scale)),p)
				if DisplayServer.get_name()!="headless": correct=correct and batch.multimesh.get_instance_transform(i).is_equal_approx(fit)
				var bounds:AABB=fit*batch.source_mesh.get_aabb()
				correct=correct and batch.batch_bounds.encloses(bounds)
				total+=1
	check(correct,"cell membership, exact bounds, shared source meshes, actual MultiMesh resources")
	check(total==int(world.get_node("Vegetation").get_meta("scatter_category_counts").Grass),"all grass instances preserved")
	check(seen.size()<=ground.get_child_count()*divisions*divisions,"bounded nonempty cells")
	check(batches>=seen.size() and models.size()<=3,"per-variant batches only")
	print("GRASS CHUNKS %dx%d: %d terrain chunks, %d occupied cells, %d batches, %d instances, %d shared meshes"%[divisions,divisions,ground.get_child_count(),seen.size(),batches,total,models.size()])
	return seen.size()

func rendering(mode: String,n: int) -> Dictionary:
	var config=load("res://scripts/vegetation_render_config.gd")
	var settings: Dictionary=config.defaults()
	settings.mode=mode
	settings.divisions.Grass=n
	return settings

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var scene: PackedScene=load("res://world.scn")
		var world:=scene.instantiate()
		root.add_child(world)
		await process_frame
		verify_batches(world,4)
		check(world.has_node("Player"),"independent playable scene")
		print("GRASS STANDALONE: %d errors / %d checks"%[errors,checks])
		quit(errors)
		return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://grass-chunks-test.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var source: Dictionary=app.importer.read_path(args[0])
	check(await app.accept_world(source),"import Studio terrain")
	check(app.current_world.get_node("Terrain").get_child_count()==64,"8x8 imported terrain")
	var config=load("res://scripts/vegetation_config.gd")
	var recipe: Dictionary=config.default_recipe(source,0)
	for category in recipe.densities: recipe.densities[category]=100 if category=="Grass" else 0
	recipe.spacing.Grass=.8
	var mix: Dictionary={"0":recipe}
	check(await app.apply_asset_choices({},"original",{},mix,rendering("baked",2)),"R21 comparison baseline")
	var baseline:=fingerprint(app.current_world)
	check(baseline.size()>100,"nontrivial baseline")
	var previous:=0
	for n in [1,2,4]:
		check(await app.apply_asset_choices({},"original",{},mix,rendering("grass_only",n)),"apply %dx%d"%[n,n])
		check(fingerprint(app.current_world)==baseline,"positions and variant identity unchanged")
		var cells:=verify_batches(app.current_world,n)
		check(cells>previous,"finer subdivision yields more occupied cells")
		previous=cells
	check(not await app.apply_asset_choices({},"original",{},mix,rendering("grass_only",99)),"reject invalid division")
	app.open_asset_panel()
	var panel=app.asset_panel.vegetation_panel
	check(panel.render_mode.get_selected_id()==1 and panel.render_mode.is_item_disabled(panel.render_mode.selected) and panel.render_settings.divisions.Grass==4,"UI preserves legacy renderer as read-only")
	panel.render_mode.select(0)
	panel.render_mode.item_selected.emit(0)
	panel.render_category.select(config.CATEGORIES.find("Grass"))
	panel.render_category.item_selected.emit(panel.render_category.selected)
	panel.render_chunks.select(1)
	panel.render_chunks.item_selected.emit(1)
	check(panel.render_settings.mode=="instanced" and panel.render_mode.item_count==2 and panel.render_settings.divisions.Grass==2 and app.render_settings.divisions.Grass==4,"current renderer editable; legacy baseline unchanged until apply")
	app.close_asset_panel()
	check(app.render_settings.divisions.Grass==4,"cancel preserves settings")
	check(app.save_project(args[1]),"export instanced world")
	check(await app.accept_world(source),"reimport with local settings")
	check(app.render_settings==rendering("grass_only",4),"renderer and subdivision persisted")
	check(fingerprint(app.current_world)==baseline,"reimport keeps placements")
	print("GRASS CHUNKS: %d errors / %d checks"%[errors,checks])
	quit(errors)
