extends SceneTree
# Headless tests inject interval summaries; they NEVER claim GPU speed.
var checks:=0
var errors:=0
var app:Node
var sample_mode:="faster"
var seen:Array=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)
func views(ms:float)->Array:
	return [{"median":ms*.9,"p90":ms},{"median":ms*.9,"p90":ms}]
func sample(settings:Dictionary,view:int,repeat:bool)->Dictionary:
	seen.append([settings.mode,view,repeat])
	if sample_mode=="cancel" and seen.size()==3:
		app.cancel_optimization()
	if sample_mode=="tie": return views(10.0)[view]
	if sample_mode=="drift" and repeat: return views(14.0)[view]
	return views(6.0 if settings.mode=="instanced" else (8.5 if settings.mode=="grass_only" else 10.0))[view]
func population(world:Node)->Array[String]:
	var result:Array[String]=[]
	for v in world.get_node("Vegetation").find_children("*","GeometryInstance3D",true,false):
		if not v.has_meta("asset_id"): continue
		for item in v.get_meta("scatter_instances",[]):
			result.append(var_to_str([v.get_meta("asset_id"),v.get_meta("scatter_category"),item]))
	result.sort()
	return result
func shapes(world:Node)->Array[String]:
	var result:Array[String]=[]
	for v in world.get_node("Vegetation").find_children("*","CollisionShape3D",true,false):
		var dim:Variant=Vector2(v.shape.radius,v.shape.height) if v.shape is CylinderShape3D else v.shape.size
		result.append(var_to_str([v.global_transform,dim]))
	result.sort()
	return result
func render_inventory(world:Node)->Dictionary:
	var meshes:=0
	var surfaces:=0
	var multimeshes:=0
	for v in world.get_node("Vegetation").find_children("*","GeometryInstance3D",true,false):
		meshes+=1
		if v is MultiMeshInstance3D:
			multimeshes+=1
			surfaces+=v.source_mesh.get_surface_count()
		elif v is MeshInstance3D: surfaces+=v.mesh.get_surface_count()
	return {"vegetation_batches":meshes,"surfaces":surfaces,"multimeshes":multimeshes}
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world:Node3D=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await process_frame
		check(world.has_node("Player/Eyes") and world.get_node("Vegetation").get_meta("scatter_count",0)>0,"portable world playable")
		check(not world.get_node("Vegetation").find_children("*","MultiMeshInstance3D",true,false).is_empty(),"chosen renderer embedded")
		print("R40 STANDALONE: ",errors," errors / ",checks," checks"); quit(errors);return
	if args.size()!=2:quit(1);return
	var auto=load("res://scripts/auto_performance.gd")
	var config=load("res://scripts/vegetation_config.gd")
	var render=load("res://scripts/vegetation_render_config.gd")
	var baseline:Dictionary=render.defaults()
	baseline.mode="baked"
	check(auto.candidates(baseline,true,true).size()==2,"only current two methods A/B, no duplicate baseline")
	check(auto.candidates(baseline,true,false).size()==2,"grass-only excluded from new trials")
	var data:Array[float]=[1,2,3,4,5,6,7,8,9,10,11,12]
	check(auto.summary(data)=={"median":6.0,"p90":11.0},"wall-time nearest rank")
	check(auto.summary([1.0,2.0]).is_empty(),"short sample invalid")
	data[0]=501
	check(auto.summary(data).is_empty(),"background stall invalid")
	check(auto.choose([views(10),views(6),views(8)],views(10))==1,"fastest meaningful result")
	check(auto.choose([views(10),views(9.8)],views(10))==0,"cap/tie stays unchanged")
	check(auto.choose([views(10),views(6)],views(13))==0,"drifting baseline invalid")
	check(auto.choose([views(10),views(6)],[])==0,"missing repeat invalid")
	var uneven:=views(5)
	uneven[1]={"median":10.0,"p90":11.0}
	check(auto.choose([views(10),uneven],views(10))==0,"opposite view regression rejected")
	check(auto.choose([views(10),[],views(7)],views(10))==2,"failed candidate ignored")
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://r40-test-"+str(Time.get_ticks_usec())+".cfg"
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import actual Studio slope")
	if app.current_world==null:quit(1);return
	var recipe:Dictionary=config.default_recipe(app.source_world,0)
	for cat in config.CATEGORIES:
		recipe.densities[cat]=100
		recipe.spacing[cat]=1.7 if cat=="Grass" else 3.0
	var mix:Dictionary={"0":recipe}
	check(await app.apply_asset_choices({},"original",{},mix,baseline),"committed mixed world")
	var old:Node=app.current_world
	var positions:=population(old)
	var blockers:=shapes(old)
	var environment:Dictionary=app.environment_profile.duplicate(true)
	var audio:Dictionary=app.audio_config.duplicate(true)
	var world_key:String=app.world_key
	var original_pose:Transform3D=old.get_node("Player").global_transform
	old.get_node("Player/Eyes").rotation.x=-.2
	var eye_pose:Transform3D=old.get_node("Player/Eyes").transform
	check(positions.size()>100 and blockers.size()>0,"nonempty populations and physics")
	print("R40 baseline structure ",render_inventory(old)," placements ",positions.size()," colliders ",blockers.size()," terrain chunks ",old.get_node("Terrain").get_child_count())
	app.open_asset_panel()
	var panel=app.asset_panel.vegetation_panel
	check(panel.optimize_button.text=="Apply & optimize performance" and not panel.performance.visible,"one beginner action; advanced hidden")
	panel.advanced_button.button_pressed=true
	check(panel.performance.visible and panel.render_mode.item_count==2 and panel.render_chunks.item_count==3,"all manual controls retained")
	app.close_asset_panel()
	await process_frame
	check(not await app.optimize_world(),"headless cannot recommend real performance")
	sample_mode="tie"
	seen.clear()
	check(not await app.optimize_world(sample),"unchanged on equal samples")
	check(app.current_world==old and app.render_settings==baseline and population(old)==positions,"tie retains original world instance and layout")
	check(seen.size()==6 and seen.back()[2],"baseline, candidate and repeat evaluated")
	check(not app.busy and not app.optimization_active and old.is_inside_tree() and old.get_node("Player").enabled,"tie unblocks play")
	sample_mode="cancel"
	seen.clear()
	check(not await app.optimize_world(sample),"cancel while trial is active")
	check(app.current_world==old and app.render_settings==baseline and old.is_inside_tree(),"cancel restores original scene")
	check(old.get_node("Player/Eyes").transform.is_equal_approx(eye_pose),"cancel restores view")
	sample_mode="faster"
	seen.clear()
	original_pose=old.get_node("Player").global_transform
	check(await app.optimize_world(sample),"meaningful improvement automatically committed")
	check(app.render_settings.mode=="instanced" and app.asset_choices.read_render(world_key)==app.render_settings,"winner saved locally")
	var winner:Node=app.current_world
	check(population(winner)==positions and shapes(winner)==blockers,"exact position, scale, rotation, model and collision parity")
	check(winner.get_node("Player").global_transform.is_equal_approx(original_pose) and winner.get_node("Player/Eyes").transform.is_equal_approx(eye_pose),"same camera and position")
	check(app.environment_profile==environment and app.audio_config==audio and app.vegetation_mix==mix,"lighting, audio and recipes unchanged")
	check(not app.optimization_active and not app.busy and winner.get_node("Player").enabled,"game ready after optimization")
	print("R40 chosen structure ",render_inventory(winner))
	check(app.save_project(args[1]),"optimized independent project export")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"reopen same world")
	check(app.render_settings.mode=="instanced" and population(app.current_world)==positions,"saved choice reused with same layout")
	print("R40 AUTO PERFORMANCE: ",errors," errors / ",checks," checks")
	DirAccess.remove_absolute(app.asset_choices.path)
	quit(errors)
