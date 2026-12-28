extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func verify(world: Node3D) -> bool:
	var buildings := world.get_node_or_null("Buildings")
	var props := world.get_node_or_null("Assets")
	if buildings==null or buildings.get_child_count()!=3 or props==null or props.get_child_count()!=1:
		printerr("Incorrect building or prop count")
		return false
	var custom: Array[Node3D] = []
	var standard := 0
	var seen := {}
	for b in buildings.get_children():
		if not b.has_meta("asset_id"):
			standard+=1
			if b.get_node_or_null("Roof")==null:
				printerr("Missing default building")
				return false
			continue
		custom.append(b)
		var fit := float(b.get_meta("asset_scale"))
		var small := is_equal_approx(fit,.5)
		var expected := Vector3(-30,-4,-30) if small else Vector3(22,-4,25)
		var yaw := -30.0 if small else 55.0
		if seen.has(fit) or (not small and not is_equal_approx(fit,1.0)) or b.position.distance_to(expected)>.02 or absf(angle_difference(b.rotation.y,deg_to_rad(yaw)))>.001:
			printerr("Building anchor/rotation/fit mismatch ",b.position," ",b.rotation_degrees," ",fit)
			return false
		seen[fit]=true
		if b.get_meta("asset_id")!=props.get_child(0).get_meta("asset_id") or b.owner!=world:
			printerr("Model ID mismatch or scene ownership lost")
			return false
		var meshes := b.find_children("*","MeshInstance3D",true,false)
		var shapes := b.find_children("*","CollisionShape3D",true,false)
		if meshes.size()!=2 or shapes.size()!=2:
			printerr("Missing imported model mesh/collision")
			return false
		var bounds := AABB()
		for i in meshes.size():
			var m := meshes[i] as MeshInstance3D
			var mat := m.mesh.surface_get_material(0) as BaseMaterial3D
			if mat==null or mat.albedo_texture==null or mat.albedo_texture.get_width()!=1 or m.owner!=world:
				printerr("Embedded material texture lost")
				return false
			var aabb := m.transform*m.mesh.get_aabb()
			bounds=aabb if i==0 else bounds.merge(aabb)
		if absf(bounds.position.y)>.02 or absf(bounds.size.x-8*fit)>.02 or absf(bounds.size.z-2*fit)>.02 or absf(bounds.size.y-3*fit)>.02:
			printerr("Model footprint or proportional fit incorrect: ",bounds)
			return false
		for shape in shapes:
			if shape.owner!=world or not shape.shape is ConcavePolygonShape3D:
				return false
	if custom.size()!=2 or standard!=1:
		return false
	await physics_frame
	await physics_frame
	for b in custom:
		var p := b.position
		var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*10,p+Vector3.DOWN))
		if hit.is_empty() or hit.collider.get_parent()!=b or absf(hit.position.y-(p.y+3*float(b.get_meta("asset_scale"))))>.02:
			printerr("Custom building collision mismatch: ",hit)
			return false
	return true

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world := (load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		if not await verify(world):
			quit(1)
			return
		print("PASS: standalone custom buildings, fit, texture and collision")
		quit()
		return
	if args.size()!=2:
		quit(1)
		return
	var app := Node.new()
	app.set_script(load("res://scripts/main.gd"))
	root.add_child(app)
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])):
		printerr("Import failed: ",app.status.text)
		quit(1)
		return
	if not await verify(app.current_world) or not app.save_project(args[1]):
		printerr("Building verification or export failed")
		quit(1)
		return
	print("PASS: packed Game imported custom Building Pad models and exported project")
	quit()
