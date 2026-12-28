extends SceneTree
# Also copied into the exported project; deliberately no Game dependencies.
const CATEGORIES=["Trees","Conifers","Dead trees","Palms","Grass","Rocks","Bushes","Flowering bushes","Plants","Flowers"]
var errors:=0
var checks:=0

func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)

func rendering(mode: String,custom:=false) -> Dictionary:
	var divisions:={}
	for cat in CATEGORIES: divisions[cat]=1
	if custom:
		divisions.Grass=2
		divisions.Bushes=4
		divisions.Rocks=2
		divisions.Conifers=2
	return {"mode":mode,"divisions":divisions}

func visuals(world: Node3D) -> Array[Node]:
	var result: Array[Node]=[]
	for visual in world.get_node("Vegetation").find_children("*","GeometryInstance3D",true,false):
		if visual.has_meta("asset_id") and visual.has_meta("scatter_instances"): result.append(visual)
	return result

func fingerprint(world: Node3D) -> Array[String]:
	var result: Array[String]=[]
	for visual in visuals(world):
		for item in visual.get_meta("scatter_instances"):
			result.append(var_to_str([visual.get_meta("scatter_category"),visual.get_meta("asset_id"),item]))
	result.sort()
	return result

func collisions(world: Node3D) -> Array[String]:
	var result: Array[String]=[]
	for node in world.get_node("Vegetation").find_children("*","CollisionShape3D",true,false):
		var shape: Shape3D=node.shape
		var dimensions: Variant=Vector2(shape.radius,shape.height) if shape is CylinderShape3D else shape.size
		var body: StaticBody3D=node.get_parent()
		result.append(var_to_str([node.global_transform,shape.get_class(),dimensions,body.collision_layer,body.collision_mask]))
	result.sort()
	return result

func verify_batches(world: Node3D,settings: Dictionary) -> Dictionary:
	var terrain:=world.get_node("Terrain")
	var veg:=world.get_node("Vegetation")
	var expected: Dictionary=veg.get_meta("scatter_category_counts")
	var counts:={}
	var model_meshes:={}
	var cells:={}
	var batches:=0
	var triangles:=0
	var correct:=true
	for cat in CATEGORIES: counts[cat]=0; cells[cat]={}
	for batch in visuals(world):
		var category: String=batch.get_meta("scatter_category")
		var n: int=settings.divisions[category]
		var items: Array=batch.get_meta("scatter_instances")
		counts[category]+=items.size()
		var must_instance: bool=settings.mode=="instanced" or (settings.mode=="grass_only" and category=="Grass")
		correct=correct and (batch is MultiMeshInstance3D)==must_instance
		correct=correct and batch.cast_shadow==(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if category=="Grass" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		if not must_instance:
			if batch is MeshInstance3D: triangles+=int(batch.mesh.get_faces().size()/3)
			continue
		if not batch is MultiMeshInstance3D:
			correct=false
			continue
		batches+=1
		var key: Vector3i=batch.get_parent().get_meta("terrain_vegetation_cell",Vector3i(-1,0,0))
		correct=correct and key.x>=0 and key.x<terrain.get_child_count() and key.y>=0 and key.y<n and key.z>=0 and key.z<n
		if key.x<0 or key.x>=terrain.get_child_count(): continue
		var mesh: MeshInstance3D=terrain.get_child(key.x).get_node("Mesh")
		var box:=mesh.transform*mesh.mesh.get_aabb()
		var rect:=Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))
		cells[category][key]=true
		var id: String=batch.get_meta("asset_id")
		correct=correct and not items.is_empty() and batch.source_mesh!=null and batch.multimesh!=null and batch.multimesh.mesh==batch.source_mesh and batch.multimesh.instance_count==items.size() and batch.multimesh.custom_aabb==batch.batch_bounds
		if model_meshes.has(id): correct=correct and model_meshes[id]==batch.source_mesh
		else: model_meshes[id]=batch.source_mesh
		triangles+=int(batch.source_mesh.get_faces().size()/3)*items.size()
		for i in items.size():
			var item: Dictionary=items[i]
			var p:Vector3=item.position
			var uv: Vector2=(Vector2(p.x,p.z)-rect.position)/rect.size
			correct=correct and rect.grow(.002).has_point(Vector2(p.x,p.z)) and clampi(floori(uv.x*n),0,n-1)==key.y and clampi(floori(uv.y*n),0,n-1)==key.z
			var fit:=Transform3D(Basis(Vector3.UP,float(item.yaw)).scaled(Vector3.ONE*float(item.scale)),p)
			correct=correct and batch.batch_bounds.encloses(fit*batch.source_mesh.get_aabb())
			if DisplayServer.get_name()!="headless": correct=correct and batch.multimesh.get_instance_transform(i).is_equal_approx(fit)
	check(correct,"correct batch type, shadows, terrain membership, exact bounds and shared geometry")
	check(counts==expected,"all ten category counts retained")
	check(triangles==int(veg.get_meta("scatter_triangle_count")),"exact original triangle count across all batches")
	var occupied:={}
	for category in CATEGORIES:
		occupied[category]=cells[category].size()
		check(occupied[category]<=terrain.get_child_count()*int(settings.divisions[category])*int(settings.divisions[category]),"bounded cells "+category)
	print("VEGETATION RENDER ",settings.mode," cells ",occupied," / ",batches," MultiMeshes / ",model_meshes.size()," shared models")
	return occupied

func verify_legacy(world: Node3D,expected: int,original: bool) -> void:
	var veg:=world.get_node("Vegetation")
	var items:=0
	var model: Mesh
	var correct:=true
	for b in veg.find_children("*","MultiMeshInstance3D",true,false):
		if not b.has_meta("legacy_forest"): continue
		var placements: Array=b.get_meta("scatter_instances")
		items+=placements.size()
		correct=correct and b.multimesh.instance_count==placements.size() and b.source_mesh!=null
		if model==null: model=b.source_mesh
		else: correct=correct and model==b.source_mesh
		if original: correct=correct and b.source_mesh.get_surface_count()==3
	check(correct and items==expected and items>0,"legacy forest shares a mesh and preserves all tree placements")
	check(int(veg.get_meta("tree_count"))==expected,"legacy tree count unchanged")

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var scene: PackedScene=load("res://world.scn")
		var world:=scene.instantiate()
		root.add_child(world)
		await process_frame
		verify_batches(world,rendering("instanced",true))
		check(world.has_node("Player"),"independent playable scene")
		check(collisions(world).size()>0,"independent physics")
		print("VEGETATION INSTANCING STANDALONE: %d errors / %d checks"%[errors,checks])
		quit(errors)
		return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://vegetation-instancing-test.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var source: Dictionary=app.importer.read_path(args[0])
	check(await app.accept_world(source),"import Studio multi-zone terrain")
	var config=load("res://scripts/vegetation_config.gd")
	var render_config=load("res://scripts/vegetation_render_config.gd")
	check(render_config.defaults().divisions==rendering("instanced").divisions,"all ten defaults 1x1")
	var legacy: Dictionary=render_config.migrate_grass({"mode":"instanced","divisions":4})
	check(legacy.mode=="instanced" and legacy.divisions.Grass==4 and legacy.divisions.Rocks==1,"R22 migration preserves grass, initializes other categories at 1x1")
	var saved:=ConfigFile.new()
	saved.set_value(app.world_key,"grass_settings",{"mode":"instanced","divisions":4})
	check(saved.save(app.asset_choices.path)==OK and app.asset_choices.read_render(app.world_key)==legacy,"load R22 preference file without losing the grass choice")
	DirAccess.remove_absolute(app.asset_choices.path)
	# Original and stylized unconfigured forest, including physics parity.
	for profile in ["original","stylized"]:
		check(await app.apply_asset_choices({},profile,{},{},rendering("baked")),"legacy baked "+profile)
		var count:=int(app.current_world.get_node("Vegetation").get_meta("tree_count"))
		var physics:=collisions(app.current_world)
		check(await app.apply_asset_choices({},profile,{},{},rendering("instanced")),"legacy instanced "+profile)
		verify_legacy(app.current_world,count,profile=="original")
		check(collisions(app.current_world)==physics,"legacy collider parity "+profile)
		if profile=="original": check(not app.current_world.get_meta("bundled_assets",false),"original procedural forest is not a bundled model")
	var mix: Dictionary={}
	for i in config.zone_count(source):
		var recipe: Dictionary=config.default_recipe(source,i)
		for cat in CATEGORIES: recipe.densities[cat]=100
		recipe.spacing.Grass=.8
		mix[str(i)]=recipe
	check(mix.size()>=2,"two authored zones")
	check(await app.apply_asset_choices({},"original",{},mix,rendering("baked")),"R21 reference")
	var baseline:=fingerprint(app.current_world)
	var physics:=collisions(app.current_world)
	var counts: Dictionary=app.current_world.get_node("Vegetation").get_meta("scatter_category_counts")
	for cat in CATEGORIES: check(int(counts[cat])>0,"nonempty category "+cat)
	check(await app.apply_asset_choices({},"original",{},mix,rendering("grass_only")),"R22 reference")
	verify_batches(app.current_world,rendering("grass_only"))
	check(fingerprint(app.current_world)==baseline and collisions(app.current_world)==physics,"R22 identical plants and physics")
	check(await app.apply_asset_choices({},"original",{},mix,rendering("instanced")),"R23 all 1x1")
	var first:=verify_batches(app.current_world,rendering("instanced"))
	check(fingerprint(app.current_world)==baseline,"R23 exact variant / transform / zone parity")
	check(collisions(app.current_world)==physics,"R23 exact physical shape / transform parity")
	check(await app.apply_asset_choices({},"original",{},mix,rendering("instanced",true)),"R23 mixed subdivisions")
	var second:=verify_batches(app.current_world,rendering("instanced",true))
	check(second.Grass>first.Grass and second.Bushes>=first.Bushes and second.Trees==first.Trees and second.Palms==first.Palms,"independent spatial divisions")
	check(fingerprint(app.current_world)==baseline and collisions(app.current_world)==physics,"chunk changes never change placements or physics")
	var invalid:=rendering("instanced",true);invalid.divisions.Trees=3
	check(not await app.apply_asset_choices({},"original",{},mix,invalid),"reject invalid category subdivision")
	invalid=rendering("instanced",true);invalid.divisions["Unknown"]=1
	check(not await app.apply_asset_choices({},"original",{},mix,invalid),"reject unknown category")
	app.open_asset_panel()
	var panel=app.asset_panel.vegetation_panel
	var category:=CATEGORIES.find("Bushes")
	panel.render_category.select(category)
	panel.render_category.item_selected.emit(category)
	check(panel.render_chunks.get_selected_id()==4,"category picker loads saved bush subdivision")
	panel.render_chunks.select(0)
	panel.render_chunks.item_selected.emit(0)
	check(panel.render_settings.divisions.Bushes==1 and panel.render_settings.divisions.Grass==2 and app.render_settings.divisions.Bushes==4,"staged category change isolated")
	app.close_asset_panel()
	check(app.render_settings==rendering("instanced",true),"cancel retains applied config")
	check(app.save_project(args[1]),"export independent instanced scene")
	check(await app.accept_world(source),"reimport saved scene")
	check(app.render_settings==rendering("instanced",true),"all category settings persisted")
	check(fingerprint(app.current_world)==baseline and collisions(app.current_world)==physics,"reimport parity")
	print("VEGETATION INSTANCING: %d errors / %d checks"%[errors,checks])
	quit(errors)
