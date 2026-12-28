extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func verify(world: Node3D) -> bool:
	var bridges := world.get_node_or_null("Bridges")
	var props := world.get_node_or_null("Assets")
	if bridges==null or bridges.get_child_count()!=3 or props==null or props.get_child_count()!=1:
		printerr("Incorrect bridge or prop count ",bridges.get_child_count() if bridges else -1)
		return false
	var custom: Array[Node3D] = []
	var standard := 0
	var seen := {}
	for b in bridges.get_children():
		if b.get_meta("bridge_type","")!="custom":
			standard+=1
			if b.get_node_or_null("Deck")==null:
				printerr("Missing default bridge")
				return false
			continue
		custom.append(b)
		var axis: String = b.get_meta("bridge_model_axis")
		var open := axis=="Z"
		var pos := Vector3(-20,-4+3.2*.30+.13,-32) if open else Vector3(25,-4+3.2*.75+.13,-15)
		var direction := Vector3(30,3.2*.30,0) if open else Vector3(20,3.2*.20,20)
		var width := 5.0 if open else 4.0
		var length := direction.length()
		var expected_deck := 2.0/7.0 if open else .125
		if seen.has(axis) or axis not in ["X","Z"] or b.position.distance_to(pos)>.04 or b.basis.z.distance_to(direction.normalized())>.005:
			printerr("Bridge anchor or slope mismatch: ",b.position," ",b.basis.z," ",axis)
			return false
		seen[axis]=true
		var scale_value: Vector3 = b.get_meta("bridge_scale")
		if not scale_value.is_equal_approx(Vector3(width/2,1,length/8)) or absf(float(b.get_meta("bridge_deck_level"))-expected_deck)>.001:
			printerr("Bridge fit or deck mismatch: ",scale_value," ",b.get_meta("bridge_deck_level"))
			return false
		if open and b.get_meta("asset_id")!=props.get_child(0).get_meta("asset_id"):
			printerr("Shared model ID mismatch")
			return false
		if b.owner!=world:
			return false
		var meshes := b.find_children("*","MeshInstance3D",true,false)
		var shapes := b.find_children("*","CollisionShape3D",true,false)
		var expected_count := 3 if open else 4
		if meshes.size()!=expected_count or shapes.size()!=expected_count:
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
		if absf(bounds.position.y+.4)>.02 or absf(bounds.size.x-width)>.02 or absf(bounds.size.z-length)>.04 or absf(bounds.size.y-(1.4 if open else 3.2))>.02:
			printerr("Bridge width/span or unchanged height incorrect: ",bounds)
			return false
		for shape in shapes:
			if shape.owner!=world or not shape.shape is ConcavePolygonShape3D:
				return false
	if custom.size()!=2 or standard!=1:
		return false
	await physics_frame
	await physics_frame
	for b in custom:
		var length := (b.get_meta("bridge_scale") as Vector3).z*8
		for fraction in [-.45,0.0,.45]:
			var p := Vector3(0,0,length*fraction)
			var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(b.to_global(p+Vector3.UP*1.5),b.to_global(p+Vector3.DOWN)))
			if hit.is_empty() or hit.collider.get_parent()!=b or absf(b.to_local(hit.position).y)>.02:
				printerr("Custom bridge deck collision mismatch: ",hit)
				return false
	return true

func invalid_fits() -> bool:
	var fitter = load("res://scripts/bridge_model.gd")
	var mesh := BoxMesh.new()
	mesh.size=Vector3(.2,.3,8)
	var records := [
		{"mesh":mesh,"transform":Transform3D(Basis.IDENTITY,Vector3(-1,.15,0))},
		{"mesh":mesh,"transform":Transform3D(Basis.IDENTITY,Vector3(1,.15,0))}
	]
	var invalid := {"footprint":Vector2(2.2,8),"records":records}
	if not fitter.fit(invalid,5,20,"Z").has("error"):
		printerr("Gap without a centre deck was accepted")
		return false
	var deck := BoxMesh.new()
	deck.size=Vector3(2,.3,8)
	var good := {"footprint":Vector2(2,8),"records":[{"mesh":deck,"transform":Transform3D(Basis.IDENTITY,Vector3(0,.15,0))}]}
	if fitter.fit(good,5,20,"Z").has("error"):
		printerr("Straight deck rejected")
		return false
	print("PASS: missing bridge deck rejected, real straight collision deck accepted")
	return true

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world := (load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		if not await verify(world):
			quit(1)
			return
		print("PASS: standalone custom bridges, anchor fit, texture and deck collision")
		quit()
		return
	if args.size()==2 and args[0]=="warning":
		var warning_app := Node.new()
		warning_app.set_script(load("res://scripts/main.gd"))
		root.add_child(warning_app)
		if not await warning_app.import_studio_world(FileAccess.get_file_as_bytes(args[1])):
			printerr("Warning world import failed: ",warning_app.status.text)
			quit(1)
			return
		if warning_app.current_world.get_node("Bridges").get_child_count()!=2 or not warning_app.world_play_message().contains("No level centre deck") or warning_app.world_warnings.is_empty():
			printerr("Missing placement warning: ",warning_app.world_play_message())
			quit(1)
			return
		print("PASS: unsuitable bridge skipped and Studio receives a readable placement warning")
		quit()
		return
	if args.size()!=2 or not invalid_fits():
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
		printerr("Bridge verification or export failed: ",app.status.text)
		quit(1)
		return
	print("PASS: packed Game imported custom Bridge Anchors models and exported project")
	quit()
