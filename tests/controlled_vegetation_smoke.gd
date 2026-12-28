extends SceneTree
const Importer = preload("res://scripts/world_importer.gd")
const Vegetation = preload("res://scripts/vegetation_asset.gd")
const Exporter = preload("res://scripts/project_exporter.gd")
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
func positions(node: Node) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for sector in node.get_children():
		for collider in sector.get_node("TrunkCollisions").get_children():
			var shape := collider.shape as CylinderShape3D
			if shape!=null:
				result.append(collider.position-Vector3.UP*shape.height*.5)
	return result
func native_only(node: Node) -> bool:
	if node.get_script()!=null or node is Area3D or (node is PhysicsBody3D and not node is StaticBody3D):
		return false
	for child in node.get_children():
		if not native_only(child):
			return false
	return true

func run() -> void:
	var importer := Importer.new()
	var data := importer.read_path("res://fixtures/studio-controlled-vegetation.zip")
	check(not data.is_empty() and data.vegetation_zones.roads.size()==1,"Actual Studio R7 ZIP includes controlled zones and road clearance")
	if data.is_empty():
		quit(1)
		return
	check(data.buildings.size()==1 and data.bridges.size()==1 and data.rivers.size()==1 and data.water_bodies.size()==1,"Authored building, bridge, river and lake coexist")
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.asset_choices.path="user://r46-legacy-controlled_vegetation_smoke-assets.cfg"
	app.audio_store.path="user://r46-legacy-controlled_vegetation_smoke-audio.cfg"
	await process_frame
	app.asset_choices.write(app.asset_choices.key_for(data),{})
	app.audio_store.write_world(preload("res://scripts/game_rules.gd").key_for(data),preload("res://scripts/audio_profiles.gd").defaults())
	await app.accept_world(data)
	var world: Node3D = app.current_world
	check(world!=null and world.has_node("Vegetation"),"Actual Game imports controlled vegetation")
	if world==null or not world.has_node("Vegetation"):
		quit(1)
		return
	var trees: Node3D = world.get_node("Vegetation")
	var points := positions(trees)
	print("GENERATED TREES ",points.size())
	check(points.size()>20 and points.size()<164 and points.size()==int(trees.get_meta("tree_count")),"Bounded nonempty deterministic tree population")
	check(app.status.text.contains("%d trees"%points.size()),"Import status shows actual tree count")
	check(world.get_node("Terrain").get_child_count()==64,"All original GLB chunks retained")
	check(world.get_node("Buildings").get_child_count()==1 and world.get_node("Bridges").get_child_count()==1 and world.get_node("Water").get_child_count()==2,"Static buildings, bridge, lake and river retained")
	var size := Vector2(120,120)
	var protected := Vegetation.protections(data,size)
	var spawn: Vector3 = world.get_node("Player").position
	var safe := true
	var planted := true
	var visible := true
	var distinct := true
	var seen := {}
	for p in points:
		var xz := Vector2(p.x,p.z)
		safe=safe and not Vegetation.blocked(xz,protected,Vector2(spawn.x,spawn.z))
		var y := Vegetation.ground(app.glb_builder,xz,size,-INF)
		planted=planted and p.is_finite() and is_finite(y) and p.y<=y+.005 and p.y>=y-.3
		var key := Vector2i(roundi(p.x*100),roundi(p.z*100))
		distinct=distinct and not seen.has(key)
		seen[key]=true
	for sector in trees.get_children():
		var n := sector.get_node("TrunkCollisions").get_child_count()
		for label in ["Trunks","LowerCrowns","UpperCrowns"]:
			var instance := sector.get_node(label) as MeshInstance3D
			visible=visible and instance!=null and instance.mesh is ArrayMesh
			if instance!=null and instance.mesh is ArrayMesh:
				var vertices: PackedVector3Array = instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				visible=visible and vertices.size()>n and vertices.size()%n==0
	# Independent geometric check (not the placement helper) against all
	# authored corridors, the rotated building pad and water rectangle.
	var outside := true
	for p in points:
		var uv := Vector2(p.x,p.z)/120.0+Vector2(.5,.5)
		for road in data.vegetation_zones.roads+data.rivers:
			for i in range(1,road.points.size()):
				var a := Vector2(road.points[i-1][0],road.points[i-1][1])
				var b := Vector2(road.points[i][0],road.points[i][1])
				outside=outside and Geometry2D.get_closest_point_to_segment(uv,a,b).distance_to(uv)*120>float(road.width)*.5+float(road.shoulder)
		for building in data.buildings:
			var delta := (uv-Vector2(building.center[0],building.center[1]))*120
			var local := delta.rotated(-deg_to_rad(float(building.rotation)))
			outside=outside and (absf(local.x)>float(building.width)*.5 or absf(local.y)>float(building.depth)*.5)
		for bridge in data.bridges:
			var a := Vector2(bridge.a[0],bridge.a[1])
			var b := Vector2(bridge.b[0],bridge.b[1])
			outside=outside and Geometry2D.get_closest_point_to_segment(uv,a,b).distance_to(uv)*120>float(bridge.width)*.5
		for lake in data.water_bodies:
			for r in lake.rects:
				outside=outside and not Rect2(r[0],r[1],r[2]-r[0],r[3]-r[1]).has_point(uv)
	check(outside,"Independent geometry excludes authored road, building, bridge, river and lake footprints")
	var in_mask := true
	for p in points:
		var uv := Vector2(p.x,p.z)/120.0+Vector2(.5,.5)
		in_mask=in_mask and uv.x<.455 and uv.distance_to(Vector2(.15,.65))>.09
	check(in_mask,"All trees are on the selected half, outside the manually erased circle")
	var zones := Vegetation.zones_for(data)
	check(Vegetation.weight_at(Vector2(.1,.2),zones)==1.0 and Vegetation.weight_at(Vector2(.9,.2),zones)==0.0 and Vegetation.weight_at(Vector2(.15,.65),zones)==0.0,"Decoded mask retains paint and erase values")
	check(safe,"Every tree avoids road, pads, bridges, river, lake and spawn")
	check(planted,"Every trunk is supported by final mesh at safe slope")
	check(distinct,"No duplicate tree positions")
	check(visible and native_only(trees),"Spatial tree batches and trunk colliders are native static assets")
	await physics_frame
	await physics_frame
	var p := points[0]+Vector3.UP
	var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p-Vector3.RIGHT*.5,p+Vector3.RIGHT*.5))
	check(not hit.is_empty() and str(hit.collider.name)=="TrunkCollisions","Physical ray hits a real static tree trunk")
	# The actual scene snapshot (not a reroll) preserves tree placement.
	var clone: Node3D = app.snapshot.instantiate()
	check(clone.has_node("Vegetation") and positions(clone.get_node("Vegetation"))==points,"Packed scene preserves exact trunk locations")
	clone.free()
	var exporter := Exporter.new()
	var path := "user://Studio-Controlled-Vegetation-R7.zip"
	check(exporter.export_project(app.snapshot,path),"Actual played-world snapshot exports independently")
	print("CONTROLLED EXPORT ",ProjectSettings.globalize_path(path))
	app.asset_choices.write(app.asset_choices.key_for(data),{})
	app.audio_store.write_world(preload("res://scripts/game_rules.gd").key_for(data),preload("res://scripts/audio_profiles.gd").defaults())
	await app.accept_world(data)
	world=app.current_world
	check(positions(world.get_node("Vegetation"))==points,"Importing the same seed produces identical tree positions")
	app.play()
	for i in 45:
		await physics_frame
	check(world.get_node("Player").is_on_floor(),"Player supported in planted world")
	# A completely submerged terrain is intentionally empty.
	var flooded:=data.duplicate(true)
	flooded.water_level=1000
	app.asset_choices.write(app.asset_choices.key_for(flooded),{})
	app.audio_store.write_world(preload("res://scripts/game_rules.gd").key_for(flooded),preload("res://scripts/audio_profiles.gd").defaults())
	await app.accept_world(flooded)
	check(int(app.current_world.get_node("Vegetation").get_meta("tree_count"))==0,"Global water suppresses submerged trees")
	var empty:=data.duplicate(true)
	var zone: Dictionary = empty.vegetation_zones.zones[0]
	var zero := PackedByteArray()
	zero.resize(int(zone.width)*int(zone.height))
	zone.weights=Marshalls.raw_to_base64(zero)
	app.asset_choices.write(app.asset_choices.key_for(empty),{})
	app.audio_store.write_world(preload("res://scripts/game_rules.gd").key_for(empty),preload("res://scripts/audio_profiles.gd").defaults())
	await app.accept_world(empty)
	check(int(app.current_world.get_node("Vegetation").get_meta("tree_count"))==0,"All-black mask produces no trees")
	var changed:=data.duplicate(true)
	changed.vegetation_zones.seed=43
	app.asset_choices.write(app.asset_choices.key_for(changed),{})
	app.audio_store.write_world(preload("res://scripts/game_rules.gd").key_for(changed),preload("res://scripts/audio_profiles.gd").defaults())
	await app.accept_world(changed)
	check(positions(app.current_world.get_node("Vegetation"))!=points,"Changing seed changes actual tree placement")
	var bad := data.duplicate(true)
	bad.vegetation_zones.zones[0].bounds=[0.6,0.0,0.4,1.0]
	check(importer.features(bad).is_empty(),"Reject reversed zone bounds")
	bad=data.duplicate(true)
	bad.vegetation_zones.zones[0].weights="AAAA"
	check(importer.features(bad).is_empty(),"Reject incorrect mask payload size")
	bad=data.duplicate(true)
	bad.vegetation_zones.zones[0].width=257
	check(importer.features(bad).is_empty(),"Reject excessive mask dimensions")
	bad=data.duplicate(true)
	bad.vegetation={"seed":42,"roads":[]}
	check(importer.features(bad).is_empty(),"Reject simultaneous automatic and controlled vegetation")
	bad=data.duplicate(true)
	bad.vegetation_zones.seed=1.5
	check(importer.features(bad).is_empty(),"Reject noninteger vegetation seed")
	bad=data.duplicate(true)
	bad.vegetation_zones.roads[0].points[0]=[1.1,0]
	check(importer.features(bad).is_empty(),"Reject out-of-bounds road point")
	bad=data.duplicate(true)
	bad.vegetation_zones.roads[0].points[1]=bad.vegetation_zones.roads[0].points[0]
	check(importer.features(bad).is_empty(),"Reject duplicate consecutive road points")
	bad=data.duplicate(true)
	bad.vegetation_zones.roads[0].width=0
	check(importer.features(bad).is_empty(),"Reject invalid road width")
	bad=data.duplicate(true)
	for i in 33:
		bad.vegetation_zones.roads.append(data.vegetation_zones.roads[0])
	check(importer.features(bad).is_empty(),"Reject excessive roads")
	bad=data.duplicate(true)
	bad.vegetation_zones.roads[0].points=[]
	for i in 8193:
		bad.vegetation_zones.roads[0].points.append([float(i%2),0.5])
	check(importer.features(bad).is_empty(),"Reject excessive road points")
	print("CONTROLLED SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
