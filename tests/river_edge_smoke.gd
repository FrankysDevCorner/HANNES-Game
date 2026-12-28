extends SceneTree
const Importer = preload("res://scripts/world_importer.gd")
const GLBBuilder = preload("res://scripts/glb_builder.gd")
const WaterAsset = preload("res://scripts/water_asset.gd")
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
func edge_coverage(vertices: PackedVector3Array,indices: PackedInt32Array,axis: int,bound: float,center: float,extent: float) -> bool:
	var other := 2 if axis==0 else 0
	var intervals: Array[Vector2] = []
	for i in range(0,indices.size(),3):
		for j in 3:
			var a := vertices[indices[i+j]]
			var b := vertices[indices[i+(j+1)%3]]
			if absf(a[axis]-bound)<.001 and absf(b[axis]-bound)<.001:
				intervals.append(Vector2(minf(a[other],b[other]),maxf(a[other],b[other])))
	intervals.sort_custom(func(a: Vector2,b: Vector2)->bool:return a.x<b.x)
	var cursor := center-extent
	for interval in intervals:
		if interval.x<=cursor+.001:
			cursor=maxf(cursor,interval.y)
	print("EDGE axis=",axis," bound=",bound," expected=",center+extent," actual=",cursor)
	return cursor>=center+extent-.001
func surface_at(vertices: PackedVector3Array,indices: PackedInt32Array,p: Vector2) -> float:
	var result := -INF
	for i in range(0,indices.size(),3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i+1]]
		var c := vertices[indices[i+2]]
		var ab := Vector2(b.x-a.x,b.z-a.z)
		var ac := Vector2(c.x-a.x,c.z-a.z)
		var ap := p-Vector2(a.x,a.z)
		var area := ab.cross(ac)
		if absf(area)<.000000001:
			continue
		var u := ap.cross(ac)/area
		var v := ab.cross(ap)/area
		if u>=-.00001 and v>=-.00001 and u+v<=1.00001:
			result=maxf(result,a.y+(b.y-a.y)*u+(c.y-a.y)*v)
	return result
func run() -> void:
	var importer := Importer.new()
	var builder := GLBBuilder.new()
	var data := importer.read_path("res://fixtures/studio-oblique-river.zip")
	check(not data.is_empty() and data.rivers.size()==1 and not data.has("water_level"),"Actual 64-chunk oblique Studio World validated")
	if data.is_empty():
		quit(1)
		return
	check(data.rivers[0].points[0]==[0.0,.25] and data.rivers[0].points[-1]==[.75,1.0],"Original snapped centerline endpoints retained")
	var world := builder.prepare(data)
	check(world!=null,"Oblique GLB imported")
	if world==null:
		quit(1)
		return
	root.add_child(world)
	await physics_frame
	await physics_frame
	check(builder.complete(),"Oblique channel built against terrain")
	var river: MeshInstance3D=world.get_node_or_null("Water/River_01")
	check(river!=null and river.mesh is ArrayMesh,"Native oblique water ribbon present")
	if river==null:
		quit(1)
		return
	var arrays := river.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bounded := true
	for v in vertices:
		bounded=bounded and v.is_finite() and absf(v.x)<=50.001 and absf(v.z)<=50.001
	check(bounded,"All oblique water triangles inside terrain rectangle")
	var half := (float(data.rivers[0].width)+float(data.rivers[0].shoulder))*.5
	var extent := half*sqrt(2.0)
	check(edge_coverage(vertices,indices,0,-50,-25,extent),"Entire angled source edge continuously covered")
	check(edge_coverage(vertices,indices,2,50,25,extent),"Entire angled mouth edge continuously covered")
	var visible := true
	# These positions are within the full-width bed, but beyond the old
	# round endpoint radius and/or the old perpendicular mesh cap.
	for p in [Vector2(-49.99,-30),Vector2(-49.99,-20),Vector2(20,49.99),Vector2(30,49.99)]:
		var ground := builder.height_at(p.x/100.0+.5,p.y/100.0+.5)
		var surface := surface_at(vertices,indices,p)
		print("RIM WEDGE ",p," ground=",ground," water=",surface)
		visible=visible and is_finite(ground) and is_finite(surface) and surface>ground+.001
	check(visible,"Previously missing wedges are terrain-carved and water-covered")
	var packed := PackedScene.new()
	check(packed.pack(world)==OK,"Corrected river remains packable as a native scene")
	var copy := packed.instantiate()
	var saved: MeshInstance3D=copy.get_node_or_null("Water/River_01")
	check(saved!=null and saved.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==vertices,"Native scene preserves exact corrected shoreline vertices")
	copy.free()
	var size := Vector2(100,100)
	check(WaterAsset.edge_extension(Vector2.ZERO,Vector2.LEFT,8,size)==0.0 and WaterAsset.edge_extension(Vector2(-50,0),Vector2.UP,8,size)==0.0,"Interior and tangential endpoints are not extended")
	check(WaterAsset.edge_extension(Vector2(-50,0),Vector2.LEFT,8,size)==0.0 and is_equal_approx(WaterAsset.edge_extension(Vector2(-50,-50),Vector2(-1,-1).normalized(),8,size),8),"Perpendicular and corner endpoints clipped correctly")
	check(WaterAsset.edge_extension(Vector2(-50,0),Vector2(-.000001,1).normalized(),8,size)<=size.length()+8,"Grazing extension is bounded")
	world.free()
	await physics_frame
	print("RIVER EDGE SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
