extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func verify(world: Node3D) -> bool:
	var assets := world.get_node_or_null("Assets")
	if assets==null or assets.get_child_count()!=2:
		printerr("Incorrect custom asset count")
		return false
	var seen := {}
	for a in assets.get_children():
		var scale_value := float(a.get_meta("asset_scale"))
		var first := is_equal_approx(scale_value,1.5)
		var pos := Vector3(-30,-4,-30) if first else Vector3(15,-4,25)
		var yaw := 45.0 if first else -90.0
		if seen.has(scale_value) or not str(a.get_meta("asset_id")).begins_with("model-") or a.position.distance_to(pos)>.02 or absf(angle_difference(a.rotation.y,deg_to_rad(yaw)))>.001:
			printerr("Wrong custom transform: ",a.position," ",a.rotation_degrees," ",scale_value)
			return false
		seen[scale_value]=true
		var meshes := a.find_children("*","MeshInstance3D",true,false)
		var shapes := a.find_children("*","CollisionShape3D",true,false)
		if meshes.size()!=2 or shapes.size()!=2 or a.owner!=world:
			printerr("Missing editable model parts or collisions")
			return false
		var minimum := INF
		var maximum := -INF
		for m in meshes:
			if m.mesh==null or m.owner!=world:
				return false
			var mat := m.mesh.surface_get_material(0) as BaseMaterial3D
			if mat==null or mat.albedo_texture==null or mat.albedo_texture.get_width()!=1:
				printerr("Embedded material texture lost")
				return false
			var b: AABB = m.transform*m.mesh.get_aabb()
			minimum=minf(minimum,b.position.y)
			maximum=maxf(maximum,b.end.y)
		if absf(minimum)>.02 or absf(maximum-3*scale_value)>.02:
			printerr("Wrong model bottom/top: ",minimum," ",maximum)
			return false
		for shape in shapes:
			if shape.owner!=world or not shape.shape is ConcavePolygonShape3D:
				return false
	await physics_frame
	await physics_frame
	for a in assets.get_children():
		var p: Vector3 = a.position
		var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*10,p+Vector3.DOWN))
		if hit.is_empty() or hit.collider.get_parent()!=a or absf(hit.position.y-(p.y+3*float(a.get_meta("asset_scale"))))>.02:
			printerr("Custom asset collision mismatch: ",hit)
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
		print("PASS: standalone custom models, embedded texture and collision")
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
		printerr("Model verification or export failed")
		quit(1)
		return
	print("PASS: packed Game imported custom GLB models and exported project")
	quit()
