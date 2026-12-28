extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var scene := load("res://world.scn") as PackedScene
	if scene==null:
		quit(1)
		return
	var world := scene.instantiate()
	root.add_child(world)
	var tree_root := world.get_node("Vegetation")
	var count := 0
	var native := true
	var aligned := true
	var finite := true
	var mask_ok := true
	for sector in tree_root.get_children():
		var colliders := sector.get_node("TrunkCollisions").get_children()
		var trunks: MeshInstance3D = sector.get_node("Trunks")
		var lower: MeshInstance3D = sector.get_node("LowerCrowns")
		var upper: MeshInstance3D = sector.get_node("UpperCrowns")
		native=native and sector.get_script()==null and trunks.get_script()==null and lower.get_script()==null and upper.get_script()==null
		native=native and trunks.mesh is ArrayMesh and lower.mesh is ArrayMesh and upper.mesh is ArrayMesh
		var vertices: PackedVector3Array = trunks.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var stride := int(vertices.size()/colliders.size())
		native=native and stride>0 and vertices.size()%colliders.size()==0
		for i in colliders.size():
			var collider := colliders[i] as CollisionShape3D
			count+=1
			var uv := Vector2(collider.position.x,collider.position.z)/120.0+Vector2(.5,.5)
			mask_ok=mask_ok and uv.x<.455 and uv.distance_to(Vector2(.15,.65))>.09
			finite=finite and collider.position.is_finite() and collider.shape is CylinderShape3D
			# Verify every group of serialized trunk vertices is centered on
			# the matching collider, with exact height and bounded radius.
			var low := INF
			var high := -INF
			var radius: float = collider.shape.radius
			for j in range(i*stride,(i+1)*stride):
				var v := vertices[j]-collider.position
				low=minf(low,v.y)
				high=maxf(high,v.y)
				aligned=aligned and Vector2(v.x,v.z).length()<=radius+.002
			aligned=aligned and absf(low+collider.shape.height*.5)<.002 and absf(high-collider.shape.height*.5)<.002
	for i in 45:
		await physics_frame
	var player: CharacterBody3D = world.get_node("Player")
	var checks := [
		count>20 and count<164 and count==int(tree_root.get_meta("tree_count")),
		mask_ok,
		native,
		finite,
		aligned,
		world.get_node("Terrain").get_child_count()==64,
		world.has_node("Water/WaterBody_01") and world.get_node("Buildings").get_child_count()==1 and world.get_node("Bridges").get_child_count()==1,
		not FileAccess.file_exists("res://scripts/vegetation_asset.gd"),
		player.is_on_floor()
	]
	for i in checks.size():
		print("CONTROLLED STANDALONE CHECK ",i+1,": ",checks[i])
	var n := checks.count(true)
	print("CONTROLLED STANDALONE SUMMARY %d/%d passed"%[n,checks.size()])
	quit(0 if n==checks.size() else 1)
