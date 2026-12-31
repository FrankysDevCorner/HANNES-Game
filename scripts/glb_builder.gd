extends "res://scripts/world_builder.gd"
## Runtime import preserves each mesh instance, material, UV, and transform.
## Collisions are generated once from the actual mesh, not a resampled heightmap.
const TERRAIN_LAYER := 8
const WorldScale = preload("res://scripts/world_scale.gd")
var original_size := Vector2.ZERO
var scale_factor := 1.0
var original_relief := 0.0
var height_factor := 1.0
var error := ""
var bounds: AABB
var mesh_records: Array[Dictionary] = []
var terrain_bodies: Array[RID] = []
var terrain_rects: Array[Rect2] = []

func collect(node: Node, parent_transform: Transform3D) -> void:
	var transform := parent_transform
	if node is Node3D:
		transform = parent_transform * node.transform
	if node is MeshInstance3D and node.mesh != null:
		mesh_records.append({"mesh":node.mesh,"transform":transform,"name":str(node.name),"override":node.material_override})
	for child in node.get_children():
		collect(child,transform)

func prepare(data: Dictionary) -> Node3D:
	error = ""
	warnings.clear()
	mesh_records.clear()
	terrain_bodies.clear()
	terrain_rects.clear()
	# Do not retain potentially large original bytes in the built scene.
	spec = data.duplicate(false)
	spec.erase("glb")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	state.create_animations = false
	if doc.append_from_buffer(data.glb,"",state) != OK:
		error = "Godot could not decode the GLB terrain."
		return null
	var source := doc.generate_scene(state)
	if source == null:
		error = "Godot could not generate a GLB scene."
		return null
	collect(source,Transform3D.IDENTITY)
	source.free()
	if mesh_records.is_empty() or mesh_records.size() > 256:
		error = "No supported terrain meshes in GLB."
		return null
	var first := true
	for record in mesh_records:
		var mesh: Mesh = record.mesh
		var transform: Transform3D = record.transform
		if not transform.is_finite() or transform.basis.determinant()<=0 or mesh.get_surface_count()==0:
			error = "Unsupported GLB mesh transform or empty surface."
			return null
		var aabb := transform * mesh.get_aabb()
		if not aabb.position.is_finite() or not aabb.size.is_finite() or aabb.size.length()>2500:
			error = "Invalid GLB bounds."
			return null
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in vertices:
				if not v.is_finite() or absf(v.x)>100000 or absf(v.y)>100000 or absf(v.z)>100000:
					error = "GLB has invalid vertex coordinates."
					return null
		bounds = aabb if first else bounds.merge(aabb)
		first = false
	if bounds.size.x<2 or bounds.size.z<2 or bounds.size.x>1000 or bounds.size.z>1000 or bounds.size.y>1000:
		error = "GLB footprint must be 2–1000 m per axis; relief at most 1000 m."
		return null
	# Normalize X/Z origin only. Preserve all relative transforms and metre scale.
	var center := bounds.get_center()
	var offset := Vector3(center.x,0,center.z)
	bounds.position -= offset
	original_size=Vector2(bounds.size.x,bounds.size.z)
	original_relief=bounds.size.y
	var base:=bounds.position.y
	scale_factor=WorldScale.validated(data.get("game_world_scale",1.0))
	if not WorldScale.fits(original_size,scale_factor):
		error="Map size exceeds the 1000 m limit."
		return null
	height_factor=WorldScale.validated_height(data.get("game_height_scale",1.0))
	if not WorldScale.fits_height(original_relief,height_factor):
		error="Map relief exceeds the 1000 m limit."
		return null
	# Keep the lowest original terrain elevation fixed; apply the same
	# affine transform to the real mesh, physics and authored water.
	var stretch:=Transform3D(Basis.from_scale(Vector3(scale_factor,height_factor,scale_factor)),Vector3(0,base*(1.0-height_factor),0))
	var stretched:=scale_factor!=1.0 or height_factor!=1.0
	if stretched: bounds=stretch*bounds
	WorldScale.apply_metadata(spec,scale_factor,height_factor,base)
	spec.erase("game_world_scale")
	spec.erase("game_height_scale")
	spec["terrain"] = {"size_x":bounds.size.x,"size_z":bounds.size.z}
	world = Node3D.new()
	world.name = "World"
	world.set_meta("world_name",str(spec.name))
	world.set_meta("geometry","glb")
	world.set_meta("source_mesh_count",mesh_records.size())
	world.set_meta("terrain_min_y",bounds.position.y)
	world.set_meta("terrain_shadow_span",bounds.size)
	var ground := group(world,"Terrain")
	for record in mesh_records:
		var instance := MeshInstance3D.new()
		instance.mesh = record.mesh
		instance.material_override = record.override
		var transform: Transform3D = record.transform
		transform.origin -= offset
		if stretched: transform=stretch*transform
		instance.transform = transform
		var box := transform*instance.mesh.get_aabb()
		terrain_rects.append(Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z)))
		# Runtime import does not rely on editor '-col' naming rules; recreate exactly
		# one static body per original mesh. Bake non-uniform basis into collision.
		var body := StaticBody3D.new()
		body.collision_layer = 1 | TERRAIN_LAYER
		var collider := CollisionShape3D.new()
		var basis := transform.basis
		if basis.is_equal_approx(basis.orthonormalized()):
			body.transform = transform
			collider.shape = instance.mesh.create_trimesh_shape()
		else:
			var faces := instance.mesh.get_faces()
			for i in faces.size():
				faces[i] = basis*faces[i]
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			body.position = transform.origin
			collider.shape = shape
		if collider.shape == null:
			world.free()
			instance.free()
			body.free()
			collider.free()
			error = "Could not generate collision for imported mesh."
			return null
		# Identity chunk container keeps its independent mesh and body editable.
		var chunk := Node3D.new()
		attach(ground,chunk,str(record.name))
		attach(chunk,instance,"Mesh")
		attach(chunk,body,"Ground")
		attach(body,collider,"Collision")
		terrain_bodies.append(body.get_rid())
	mesh_records.clear()
	return world

func hit_at(u: float,v: float) -> Dictionary:
	if u<0 or u>1 or v<0 or v>1:
		return {}
	var x := (u-.5)*bounds.size.x
	var z := (v-.5)*bounds.size.z
	var query := PhysicsRayQueryParameters3D.create(Vector3(x,bounds.end.y+2,z),Vector3(x,bounds.position.y-2,z),TERRAIN_LAYER)
	query.hit_back_faces = false
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not terrain_bodies.has(hit.rid):
		return {}
	return hit

func height_at(u: float,v: float) -> float:
	var hit := hit_at(u,v)
	return NAN if hit.is_empty() else float(hit.position.y)

func clear_spawn(p: Vector3) -> bool:
	for a in spec.get("assets",[]):
		var center := position_at(a.center)
		if center.is_finite() and PlacementAsset.blocks(a,Vector2(center.x,center.z),Vector2(p.x,p.z),.8):
			return false
	for b in spec.buildings:
		var center := position_at(b.center)
		if not center.is_finite():
			continue
		var local := (p-center).rotated(Vector3.UP,deg_to_rad(float(b.get("rotation",0))))
		if absf(local.x)<float(b.width)/2+.8 and absf(local.z)<float(b.depth)/2+.8:
			return false
	for b in spec.bridges:
		var a := position_at(b.a)
		var c := position_at(b.b)
		if a.is_finite() and c.is_finite():
			var near := Geometry2D.get_closest_point_to_segment(Vector2(p.x,p.z),Vector2(a.x,a.z),Vector2(c.x,c.z))
			if near.distance_to(Vector2(p.x,p.z))<float(b.width)/2+.8:
				return false
	return true

# Sample the actual chunk colliders once, before the player enters the tree.
# Measure the visible terrain in a fan so a narrow gap cannot win on its own.
func view_distance(eye:Vector3, heading:float) -> float:
	var direction:=Vector3.FORWARD.rotated(Vector3.UP,heading)
	var ray:=PhysicsRayQueryParameters3D.create(eye,eye+direction*30.0,TERRAIN_LAYER)
	var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
	var distance:=30.0 if hit.is_empty() else eye.distance_to(hit.position)
	# Empty space outside the playable footprint is not an open valley.
	for axis in [0,2]:
		if absf(direction[axis])<0.0001: continue
		var edge:float=bounds.end[axis] if direction[axis]>0.0 else bounds.position[axis]
		distance=minf(distance,(edge-eye[axis])/direction[axis])
	return maxf(distance,0.0)

func open_spawn_heading(pos:Vector3) -> float:
	var eye:=pos+Vector3.UP*1.6
	var front:=view_distance(eye,0.0)
	if front>=8.0: return 0.0
	const COUNT:=24
	var distances:Array[float]=[front]
	for i in range(1,COUNT):
		distances.append(view_distance(eye,TAU*i/COUNT))
	var best:=0
	var best_score:=0.0
	for i in COUNT:
		var near_side:=minf(distances[(i+1)%COUNT],distances[(i+COUNT-1)%COUNT])
		var score:=0.5*distances[i]+0.5*near_side
		if i==0: best_score=score
		if distances[i]>front+2.0 and score>best_score:
			best=i
			best_score=score
	return wrapf(360.0*best/COUNT,-180.0,180.0)

func complete() -> bool:
	# Called with candidate in the scene tree after physics synchronization.
	var choices: Array = [spec.spawn]
	for radius in [0.025,0.05,0.1,0.2,0.35]:
		for i in 12:
			var theta := TAU*i/12.0
			choices.append([float(spec.spawn[0])+cos(theta)*radius,float(spec.spawn[1])+sin(theta)*radius])
	# A wider deterministic search for steep or partial terrains.
	for z in range(1,10):
		for x in range(1,10):
			choices.append([x/10.0,z/10.0])
	for p in choices:
		var hit := hit_at(p[0],p[1])
		if hit.is_empty() or hit.normal.y<cos(deg_to_rad(45)):
			continue
		var pos: Vector3 = hit.position
		# Require support around the capsule footprint and avoid planned objects.
		var good := true
		for delta in [Vector2(.4,0),Vector2(-.4,0),Vector2(0,.4),Vector2(0,-.4)]:
			var edge := hit_at(p[0]+delta.x/bounds.size.x,p[1]+delta.y/bounds.size.z)
			if edge.is_empty() or absf(edge.position.y-pos.y)>.4:
				good = false
				break
		if not good or not clear_spawn(pos):
			continue
		if p != spec.spawn:
			warnings.append("Spawn moved to nearby walkable ground.")
		var heading:=float(spec.get("spawn_yaw",0))
		if p!=spec.spawn and spec.get("auto_spawn_view",false) and heading==0.0:
			heading=open_spawn_heading(pos)
		finish_world(pos,heading)
		return true
	error = "No safe player spawn found on the imported GLB terrain."
	return false
