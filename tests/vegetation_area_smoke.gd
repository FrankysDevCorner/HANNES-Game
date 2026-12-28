extends SceneTree
# Original real Studio masks, resized ground, rendered placement parity,
# bounded high-density grids, standalone export.
var checks:=0
var errors:=0
var app:Node
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)
func veg()->Node: return app.current_world.get_node("Vegetation")
func inventory(world:Node)->Array[String]:
	var result:Array[String]=[]
	for visual in world.get_node("Vegetation").find_children("*","GeometryInstance3D",true,false):
		if not visual.has_meta("asset_id"): continue
		for item in visual.get_meta("scatter_instances",[]):
			result.append(var_to_str([visual.get_meta("asset_id"),visual.get_meta("scatter_category"),item]))
	result.sort()
	return result
func valid_budget(stats:Dictionary)->bool:
	for family in stats:
		var s:Dictionary=stats[family]
		if s.placements>s.cap or s.candidates>s.candidate_budget or s.triangles>s.triangle_limit: return false
	return true
func actual_budget(world:Node)->bool:
	var v:=world.get_node("Vegetation")
	var stats:Dictionary=v.get_meta("scatter_grid_stats",{})
	var count:=0
	var triangles:=0
	for family in stats:
		count+=int(stats[family].placements)
		triangles+=int(stats[family].triangles)
	return count==v.get_meta("scatter_count",0) and triangles==v.get_meta("scatter_triangle_count",0) and valid_budget(stats)
func model_geometry(world:Node)->bool:
	var total:=0
	for visual in world.get_node("Vegetation").find_children("*","GeometryInstance3D",true,false):
		if not visual.has_meta("asset_id"): continue
		var placements:Array=visual.get_meta("scatter_instances",[])
		if visual is MultiMeshInstance3D:
			var model_mesh:Mesh=visual.source_mesh
			total+=int(model_mesh.get_faces().size()/3)*placements.size()
			if visual.multimesh.instance_count!=placements.size(): return false
		elif visual is MeshInstance3D:
			total+=int(visual.mesh.get_faces().size()/3)
	return total==world.get_node("Vegetation").get_meta("scatter_triangle_count",0)
func apply(mix:Variant=null,rendering:Variant=null,factor:Variant=null)->bool:
	return await app.apply_asset_choices(app.anchor_choices,app.forest_profile,null,mix,rendering,"",factor)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world:Node3D=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await process_frame
		var v:=world.get_node("Vegetation")
		check(v.get_meta("vegetation_budget_scale")==4.0 and actual_budget(world),"portable area budget stats and placements")
		check(model_geometry(world),"portable actual instanced triangle and count parity")
		check(v.get_meta("scatter_category_counts").Grass>1000 and world.has_node("Player/Eyes"),"dense independently playable vegetation")
		print("R43 STANDALONE: ",errors," errors / ",checks," checks"); quit(errors);return
	if args.size()!=2: quit(1);return
	var layout=load("res://scripts/vegetation_layout.gd")
	var config=load("res://scripts/vegetation_config.gd")
	check(layout.budget_scale(1.0)==1.0 and layout.budget_scale(1.5)==2.25 and layout.budget_scale(2.0)==4.0 and layout.budget_scale(8.0)==4.0,"area-proportional bounded growth")
	check(layout.candidate_budget(1000,.3)==3334 and layout.candidate_budget(1000,.01)==4000,"separate density-aware bounded candidate work")
	var one:Dictionary={"width":3,"height":3,"data":PackedByteArray([0,0,0,0,0,0,0,0,255]),"rect":Rect2(0,0,1,1)}
	var painted:Rect2=layout.painted_rect(one)
	check(painted.is_equal_approx(Rect2(.75,.75,.25,.25)),"conservative nearest-raster edge bounds")
	var empty:Dictionary=one.duplicate(true);empty.data=PackedByteArray([0,0,0,0,0,0,0,0,0])
	check(not layout.painted_rect(empty).has_area(),"all-black mask produces no candidates")
	var full:Array[Rect2]=[Rect2(0,0,1,1)]
	var sparse:Array[Rect2]=[Rect2(.1,.1,.2,.2),Rect2(.1,.1,.2,.2),Rect2(.8,.8,.1,.1)]
	var big:Dictionary=layout.plan(Vector2(1000,1000),.2,128000,full)
	check(big.cells.size()<=128000 and big.spacing>.2,"very large world hard ceiling")
	var partial:Dictionary=layout.plan(Vector2(1000,1000),.2,128000,sparse)
	check(partial.cells.size()<=128000 and partial.spacing<big.spacing and partial.cells.size()>0,"sparse masks allocate finer grid")
	var seen:={}
	for cell in partial.cells: seen[cell]=true
	check(seen.size()==partial.cells.size(),"overlapping extents produce one candidate per lattice cell")
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://r43-test-"+str(Time.get_ticks_usec())+".cfg"
	var input:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(input),"import real Studio terrain with mask")
	if app.current_world==null:quit(1);return
	var recipe:Dictionary=config.default_recipe(app.source_world,0)
	for cat in config.CATEGORIES: recipe.densities[cat]=0
	recipe.densities.Grass=70
	recipe.spacing.Grass=.65
	recipe.densities.Trees=50
	recipe.densities.Rocks=35
	recipe.densities.Bushes=45
	recipe.densities.Plants=50
	var mix:Dictionary={"0":recipe}
	var render:Dictionary=app.render_settings.duplicate(true)
	render.mode="instanced"
	check(await apply(mix,render),"original-size mixed recipe")
	var baseline:Dictionary=veg().get_meta("scatter_category_counts").duplicate(true)
	var baseline_inventory:=inventory(app.current_world)
	check(baseline.Grass>100 and not veg().has_meta("scatter_grid_stats"),"original size keeps historical placement")
	check(await apply(null,null,2.0),"enlarge actual world to double width")
	var enlarged:Dictionary=veg().get_meta("scatter_category_counts")
	var stats:Dictionary=veg().get_meta("scatter_grid_stats")
	print("R43 counts original=",baseline," doubled=",enlarged," stats=",stats)
	check(veg().get_meta("vegetation_budget_scale")==4.0 and actual_budget(app.current_world),"scaled family budgets respected")
	check(enlarged.Grass>=baseline.Grass*3,"grass coverage scales with footprint")
	check(enlarged.Trees>baseline.Trees*2 and enlarged.Rocks>baseline.Rocks*2 and enlarged.Bushes>baseline.Bushes*2 and enlarged.Plants>baseline.Plants*2,"all enabled families grow with area")
	check(stats.Grass.grid<=.75 and stats.Grass.target==.65,"metre spacing stays close to recipe")
	check(app.vegetation_mix==mix and app.world_scale==2.0,"no hidden recipe or model-scale edits")
	var enlarged_inventory:=inventory(app.current_world)
	check(model_geometry(app.current_world),"actual multimesh instance and triangle accounting")
	app.open_asset_panel()
	var editor=app.asset_panel
	editor.show_vegetation(true)
	await process_frame
	await process_frame
	check(editor.vegetation_panel.coverage_label.visible and editor.vegetation_panel.coverage_label.text.contains("vegetation budget ×4.0") and editor.vegetation_panel.coverage_label.tooltip_text.contains("Grid spacing is not the final gap") and editor.dock.get_global_rect().encloses(editor.vegetation_panel.coverage_label.get_global_rect()),"honest committed density feedback fits inspector")
	app.close_asset_panel()
	await process_frame
	var baked:=render.duplicate(true)
	baked.mode="baked"
	check(await apply(null,baked),"baked mode builds enlarged world")
	check(inventory(app.current_world)==enlarged_inventory and model_geometry(app.current_world),"baked and MultiMesh use identical placements and triangles")
	check(await apply(null,render),"restore MultiMesh")
	check(app.save_project(args[1]),"export dense independent scene")
	check(await app.import_studio_world(input) and inventory(app.current_world)==enlarged_inventory,"deterministic scaled reimport")
	check(await apply(null,null,1.0) and inventory(app.current_world)==baseline_inventory and not veg().has_meta("scatter_grid_stats"),"reset returns exact historical placements")
	# Stress a large footprint with grass-only mix; no extra authored geometry.
	var large_recipe:Dictionary=recipe.duplicate(true)
	for cat in config.CATEGORIES: large_recipe.densities[cat]=0
	large_recipe.densities.Grass=100
	large_recipe.spacing.Grass=.4
	check(await apply({"0":large_recipe},render,4.0),"large dense grass world")
	stats=veg().get_meta("scatter_grid_stats")
	print("R43 large grass stats ",stats.Grass)
	check(stats.Grass.placements>enlarged.Grass and stats.Grass.cap<=128000 and stats.Grass.limited and actual_budget(app.current_world),"large world increases coverage while reporting real ceiling")
	check(stats.Grass.triangle_limit<=16800000 and stats.Grass.candidates<=512000,"large grass bounded memory/work budget")
	check(model_geometry(app.current_world),"large footprint actual GPU batch counts")
	print("R43 VEGETATION AREA: ",errors," errors / ",checks," checks")
	DirAccess.remove_absolute(app.asset_choices.path)
	quit(errors)
