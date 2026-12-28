extends SceneTree
# Geometry, not stored pivot metadata, is evaluated on a real Studio slope.
const CATEGORIES: Array[String]=["Trees","Conifers","Dead trees","Palms","Grass","Rocks","Bushes","Flowering bushes","Plants","Flowers"]
var errors:=0
var checks:=0
class PlaneProbe extends RefCounted:
	var gradient:=Vector2(.42,.19)
	var hole:=false
	func height_at(u:float,v:float)->float:
		var p:=(Vector2(u,v)-Vector2(.5,.5))*Vector2(100,100)
		if hole and p.x<-.5:return NAN
		return p.dot(gradient)
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)
func settle()->void:
	await process_frame
	await physics_frame
	await physics_frame
func primitive(size:Vector3,position:Vector3)->Dictionary:
	var mesh:=BoxMesh.new()
	mesh.size=size
	return {"mesh":mesh,"transform":Transform3D(Basis.IDENTITY,position)}
func rendering(mode:String)->Dictionary:
	var cells:={}
	for cat in CATEGORIES:cells[cat]=1
	cells.Grass=2
	cells.Rocks=2
	return {"mode":mode,"divisions":cells}
func visuals(world:Node)->Array[Node]:
	var result:Array[Node]=[]
	for v in world.get_node("Vegetation").find_children("*","GeometryInstance3D",true,false):
		if v.has_meta("asset_id"): result.append(v)
	return result
func fingerprint(world:Node)->Array[String]:
	var result:Array[String]=[]
	for v in visuals(world):
		for item in v.get_meta("scatter_instances"):
			result.append(var_to_str([v.get_meta("asset_id"),item]))
	result.sort()
	return result
func collision_fingerprint(world:Node)->Array[String]:
	var result:Array[String]=[]
	for col in world.get_node("Vegetation").find_children("*","CollisionShape3D",true,false):
		var dimensions:Variant=Vector2(col.shape.radius,col.shape.height) if col.shape is CylinderShape3D else col.shape.size
		result.append(var_to_str([col.transform,dimensions]))
	result.sort()
	return result
func hit(world:Node3D,x:float,z:float)->float:
	var query:=PhysicsRayQueryParameters3D.create(Vector3(x,1000,z),Vector3(x,-1000,z),8)
	query.hit_back_faces=false
	var result:=world.get_world_3d().direct_space_state.intersect_ray(query)
	return NAN if result.is_empty() else result.position.y
func plane(world:Node3D)->Vector3:
	var h:=hit(world,0,0)
	return Vector3((hit(world,4,0)-h)/4.0,h,(hit(world,0,4)-h)/4.0)
func height(p:Vector3,coeff:Vector3)->float:
	return p.x*coeff.x+coeff.y+p.z*coeff.z
func basal_vertices(mesh:Mesh)->PackedVector3Array:
	var pts:=PackedVector3Array()
	var min_y:=INF
	var max_y:=-INF
	for surface in mesh.get_surface_count():
		var vertices:PackedVector3Array=mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		pts.append_array(vertices)
		for p in vertices:min_y=minf(min_y,p.y);max_y=maxf(max_y,p.y)
	var result:=PackedVector3Array()
	var band:=clampf((max_y-min_y)*.05,.008,.12)
	for p in pts:
		if p.y<=min_y+band:result.append(p)
	return result
func geometry_metrics(world:Node3D)->Dictionary:
	var coeff:=plane(world)
	var correct:=true
	var old_worst:=0.0
	var new_worst:=0.0
	var total:=0
	var categories:={}
	var model_points:={}
	for v in visuals(world):
		if not v is MultiMeshInstance3D:
			correct=false
			continue
		var id:String=v.get_meta("asset_id")
		var cat:String=v.get_meta("scatter_category")
		if not model_points.has(id):model_points[id]=basal_vertices(v.source_mesh)
		var points:PackedVector3Array=model_points[id]
		categories[cat]=int(categories.get(cat,0))+v.get_meta("scatter_instances").size()
		for item in v.get_meta("scatter_instances"):
			var basis:=Basis(Vector3.UP,float(item.yaw)).scaled(Vector3.ONE*float(item.scale))
			var origin:Vector3=item.position
			var old_origin:=Vector3(origin.x,height(origin,coeff),origin.z)
			var gap:=-INF
			var low_clearance:=INF
			for local in points:
				var p:=origin+basis*local
				var old:=old_origin+basis*local
				var delta:=p.y-height(p,coeff)
				gap=maxf(gap,delta)
				low_clearance=minf(low_clearance,delta)
				old_worst=maxf(old_worst,old.y-height(old,coeff))
			# One real basal vertex must penetrate the plane; no object may
			# be completely suspended. Bound residual lower-edge overhang.
			correct=correct and low_clearance<=.008 and gap<=.095
			new_worst=maxf(new_worst,gap)
			total+=1
	return {"correct":correct,"categories":categories,"old_worst":old_worst,"new_worst":new_worst,"total":total,"coeff":coeff}
func standalone()->void:
	var world:Node3D=(load("res://world.scn") as PackedScene).instantiate()
	root.add_child(world)
	await settle()
	var metrics:=geometry_metrics(world)
	check(metrics.correct and metrics.categories.size()==10 and metrics.total>100,"standalone embedded geometry stays planted")
	check(metrics.new_worst<metrics.old_worst and metrics.old_worst>.15,"standalone correction retained")
	check(collision_fingerprint(world).size()>0 and world.has_node("Player"),"independent playable scene with tree/rock colliders")
	print("R39 STANDALONE: ",errors," errors / ",checks," checks")
	quit(errors)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		await standalone();return
	if args.size()!=2:quit(1);return
	var Grounding=load("res://scripts/vegetation_grounding.gd")
	var probe:=PlaneProbe.new()
	var size:=Vector2(100,100)
	var stem:Dictionary={"records":[primitive(Vector3(.5,3,.5),Vector3(-2,1.5,0)),primitive(Vector3(7,1,6),Vector3(0,4,0))]}
	var support:Dictionary=Grounding.profile(stem)
	check(support.points.size()<=9 and support.points.size()>=4 and support.base_y==0,"actual bounded basal vertex profile")
	check(support.points[0].x< -1.7 and support.points[0].x> -2.3,"offset trunk rather than canopy bounding box")
	check(Grounding.profile(stem)==support,"model support profile is cached")
	var y:float=Grounding.fit(probe,Vector2.ZERO,size,0,1.0,0.0,support,-INF)
	check(y<-.85 and y> -1.1,"downhill offset trunk touches actual soil, rather than floating")
	var uphill:float=Grounding.fit(probe,Vector2.ZERO,size,0,1.0,PI,support,-INF)
	check(uphill>.65,"yaw rotates support footprint to uphill side")
	var broad:Dictionary=Grounding.profile({"records":[primitive(Vector3(2,2.5,2),Vector3(0,1.25,0))]})
	y=Grounding.fit(probe,Vector2.ZERO,size,0,1.0,0,broad,-INF)
	check(absf(y+.645)<.002,"wide stone base embedded to downhill edge of diagonal slope")
	var rotated:float=Grounding.fit(probe,Vector2.ZERO,size,0,1.4,PI*.25,broad,-INF)
	check(rotated<y,"scale and yaw applied before sampling")
	probe.gradient=Vector2.ZERO
	check(absf(Grounding.fit(probe,Vector2.ZERO,size,0,1.0,0,broad,-INF)+.035)<.001,"flat terrain only shallow embed")
	probe.gradient=Vector2(.42,.19)
	probe.hole=true
	check(not is_finite(Grounding.fit(probe,Vector2.ZERO,size,0,1.0,0,broad,-INF)),"missing base terrain rejected")
	probe.hole=false
	check(not is_finite(Grounding.fit(probe,Vector2(49.8,0),size,20,1.0,0,broad,-INF)),"footprint crossing world edge rejected")
	check(not is_finite(Grounding.fit(probe,Vector2.ZERO,size,0,1.0,0,broad,-.15)),"wet support point rejected")
	probe.gradient=Vector2(2,0)
	check(not is_finite(Grounding.fit(probe,Vector2.ZERO,size,0,1.0,0,broad,-INF)),"excessive burial rejected")
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.asset_choices.path="user://r39-ground-test.cfg"
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import real chunked Studio slope")
	if app.current_world==null:quit(1);return
	check(app.current_world.get_node("Terrain").get_child_count()==16 and app.current_world.get_node("Vegetation").get_meta("tree_count",0)>0,"legacy forest on actual slope")
	var config=load("res://scripts/vegetation_config.gd")
	var recipe:Dictionary=config.default_recipe(app.source_world,0)
	for cat in CATEGORIES:
		recipe.densities[cat]=100
		recipe.spacing[cat]=1.7 if cat=="Grass" else 3.0
	recipe.variation=25
	recipe.random_rotation=true
	var mix:Dictionary={"0":recipe}
	var start:=Time.get_ticks_msec()
	check(await app.apply_asset_choices({},"original",{},mix,rendering("baked")),"baked grounded vegetation")
	var baked:=fingerprint(app.current_world)
	var physics:=collision_fingerprint(app.current_world)
	check(await app.apply_asset_choices({},"original",{},mix,rendering("grass_only")) and fingerprint(app.current_world)==baked and collision_fingerprint(app.current_world)==physics,"grass-only respects corrected transforms and collision parity")
	check(await app.apply_asset_choices({},"original",{},mix,rendering("instanced")) and fingerprint(app.current_world)==baked and collision_fingerprint(app.current_world)==physics,"all-category MultiMesh respects corrected transforms and collision parity")
	await settle()
	var metrics:=geometry_metrics(app.current_world)
	print("R39 slope metrics: ",metrics," rebuilds ms ",Time.get_ticks_msec()-start)
	check(metrics.categories.size()==10 and metrics.total>100 and absf(Vector2(metrics.coeff.x,metrics.coeff.z).length()-.461)<.01,"all ten categories on actual ~25 degree slope")
	check(metrics.correct,"actual basal vertices contact the inclined terrain; no wholly suspended model")
	check(metrics.old_worst>.15 and metrics.new_worst<metrics.old_worst*.35,"geometric old centre-only gap materially reduced")
	check(app.save_project(args[1]),"portable grounded export")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])) and fingerprint(app.current_world)==baked,"deterministic reimport and saved configuration")
	app.queue_free()
	await settle()
	print("R39 GROUNDING: ",errors," errors / ",checks," checks")
	quit(errors)
