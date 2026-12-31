extends RefCounted
const PlacementAsset = preload("res://scripts/placement_asset.gd")
const Walker = preload("res://scripts/walker.gd")
const CustomModel = preload("res://scripts/custom_model.gd")
const BuildingAsset = preload("res://scripts/building_asset.gd")
const BridgeModel = preload("res://scripts/bridge_model.gd")
const BridgeAsset = preload("res://scripts/bridge_asset.gd")
const WaterAsset = preload("res://scripts/water_asset.gd")
const VegetationAsset = preload("res://scripts/vegetation_asset.gd")
const CHUNK := 64
var spec: Dictionary
var world: Node3D
var warnings: Array[String] = []

func attach(parent: Node, child: Node, label: String) -> void:
	child.name = label
	parent.add_child(child, true)
	child.owner = world

func group(parent: Node, label: String) -> Node3D:
	var node := Node3D.new()
	attach(parent,node,label)
	return node

func material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	return m

func height_at(u: float, v: float) -> float:
	var t: Dictionary = spec.terrain
	var w := int(t.width)
	var h := int(t.height)
	var x := clampf(u,0,1)*(w-1)
	var z := clampf(v,0,1)*(h-1)
	var ix := mini(int(x),w-2)
	var iz := mini(int(z),h-2)
	var fx := x-ix
	var fz := z-iz
	var a: PackedFloat32Array = spec.samples
	# Match rendered triangle diagonal, not an independent bilinear surface.
	var value: float
	if fx+fz <= 1:
		value = a[iz*w+ix] + fx*(a[iz*w+ix+1]-a[iz*w+ix]) + fz*(a[(iz+1)*w+ix]-a[iz*w+ix])
	else:
		value = a[(iz+1)*w+ix+1] + (1-fx)*(a[(iz+1)*w+ix]-a[(iz+1)*w+ix+1]) + (1-fz)*(a[iz*w+ix+1]-a[(iz+1)*w+ix+1])
	return value*float(t.height_scale)+float(t.height_offset)

func position_at(p: Array) -> Vector3:
	return Vector3((float(p[0])-.5)*float(spec.terrain.size_x), height_at(p[0],p[1]),(float(p[1])-.5)*float(spec.terrain.size_z))

func uv_at(p: Vector3) -> Vector2:
	return Vector2(p.x/float(spec.terrain.size_x)+.5,p.z/float(spec.terrain.size_z)+.5)

func terrain_chunk(parent: Node3D, x0: int, z0: int, x1: int, z1: int, mat: Material) -> void:
	var t: Dictionary = spec.terrain
	var w := int(t.width)
	var h := int(t.height)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var dx := 1.0/(w-1)
	var dz := 1.0/(h-1)
	for z in range(z0,z1+1):
		for x in range(x0,x1+1):
			var u := x*dx
			var v := z*dz
			var y := height_at(u,v)
			verts.append(Vector3((u-.5)*float(t.size_x),y,(v-.5)*float(t.size_z)))
			var normal := Vector3((height_at(u-dx,v)-height_at(u+dx,v))/(2*dx*float(t.size_x)),1,(height_at(u,v-dz)-height_at(u,v+dz))/(2*dz*float(t.size_z))).normalized()
			normals.append(normal)
			uvs.append(Vector2(u,v))
			var col := Color("#657d50").lerp(Color("#9b9b86"),clampf((1-normal.y)*2.5,0,1))
			if y < float(t.height_offset)+float(t.height_scale)*.16:
				col = Color("#405e5a")
			colors.append(col)
	var stride := x1-x0+1
	for z in z1-z0:
		for x in x1-x0:
			var a := z*stride+x
			indices.append_array(PackedInt32Array([a,a+1,a+stride,a+1,a+stride+1,a+stride]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,mat)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	attach(parent,instance,"Chunk_%d_%d" % [x0,z0])
	var body := StaticBody3D.new()
	body.collision_layer = 1 | 8 # Terrain-only ray layer, shared with GLB chunks.
	attach(instance,body,"Ground")
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	attach(body,collider,"Collision")

func box(parent: Node3D, label: String, size: Vector3, pos: Vector3, mat: Material, solid := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	node.mesh = mesh
	node.position = pos
	attach(parent,node,label)
	if solid:
		var body := StaticBody3D.new()
		attach(node,body,"Body")
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		attach(body,collider,"Collision")
	return node

func building(parent: Node3D, b: Dictionary, idx: int) -> void:
	var p := position_at(b.center)
	if not is_finite(p.y):
		warnings.append("Building %d skipped: no ground at pad." % idx)
		return
	var w := float(b.width)
	var d := float(b.depth)
	var angle := deg_to_rad(float(b.get("rotation",0)))
	# Sample the entire footprint, including edges. Never silently place on a cliff.
	var low := p.y
	var high := p.y
	for x in range(5):
		for z in range(5):
			var local := Vector3((x/4.0-.5)*w,0,(z/4.0-.5)*d).rotated(Vector3.UP,-angle)
			var uv := uv_at(p+local)
			if uv.x < 0 or uv.x > 1 or uv.y < 0 or uv.y > 1:
				warnings.append("Building %d crosses the world boundary." % idx)
				return
			var y := height_at(uv.x,uv.y)
			if not is_finite(y):
				warnings.append("Building %d skipped: incomplete ground footprint." % idx)
				return
			low = minf(low,y)
			high = maxf(high,y)
	if high-low > 1.0:
		warnings.append("Building %d skipped: pad is not level." % idx)
		return
	var g := group(parent,"Building_%02d" % idx)
	g.position = Vector3(p.x,high,p.z)
	g.rotation.y = -angle
	if b.has("model"):
		var template: Dictionary = spec.model_templates[b.model]
		var footprint: Vector2 = template.footprint
		# Never stretch a user model; preserve its metre scale when it fits.
		var fit := minf(1.0,minf(w/footprint.x,d/footprint.y))
		g.set_meta("asset_id",b.model)
		g.set_meta("asset_scale",fit)
		g.set_meta("asset_name",template.name)
		if high-low>.02:
			# Fill only the gap below the fitted footprint; top flush with model.
			var fill := high-low+.05
			box(g,"Foundation",Vector3(footprint.x*fit,fill,footprint.y*fit),Vector3(0,-fill*.5,0),material(Color("#777d76")))
		CustomModel.populate(self,g,template,fit)
	else:
		BuildingAsset.populate(self,g,w,d,high-low)

func bridge(parent: Node3D, b: Dictionary, idx: int) -> void:
	var a := position_at(b.a)+Vector3.UP*.13
	var c := position_at(b.b)+Vector3.UP*.13
	if not a.is_finite() or not c.is_finite():
		warnings.append("Bridge %d skipped: no ground at anchor." % idx)
		return
	var span := c-a
	var horizontal := Vector2(span.x,span.z).length()
	if horizontal < 3 or horizontal > 100 or absf(span.y)/horizontal > tan(deg_to_rad(20)):
		warnings.append("Bridge %d skipped: span or grade outside placement limits." % idx)
		return
	var width := float(b.width)
	var forward := span.normalized()
	var side := Vector3.UP.cross(forward).normalized()
	# Check the full deck width on the final terrain, including both anchor edges.
	# Holes below a bridge are allowed; surfaces penetrating its deck are not.
	for i in range(41):
		for lane in [-.5,-.25,0.0,.25,.5]:
			var p := a.lerp(c,i/40.0)+side*width*float(lane)
			var uv := uv_at(p)
			if uv.x<0 or uv.x>1 or uv.y<0 or uv.y>1:
				warnings.append("Bridge %d crosses the world boundary." % idx)
				return
			var ground_y := height_at(uv.x,uv.y)
			if is_finite(ground_y) and ground_y>p.y+.12:
				warnings.append("Bridge %d skipped: terrain obstructs the deck." % idx)
				return
			if (i==0 or i==40) and not is_finite(ground_y):
				warnings.append("Bridge %d skipped: incomplete anchor footprint." % idx)
				return
	var fit := {}
	if b.has("model"):
		fit=BridgeModel.fit(spec.model_templates[b.model],width,span.length(),b.get("axis","Auto"),b.get("deck"))
		if fit.has("error"):
			warnings.append("Bridge %d skipped: %s" % [idx,fit.error])
			return
	var g := group(parent,"Bridge_%02d" % idx)
	g.position = (a+c)*.5
	g.basis = Basis(side,forward.cross(side).normalized(),forward)
	if b.has("model"):
		var template: Dictionary = spec.model_templates[b.model]
		g.set_meta("bridge_type","custom")
		g.set_meta("asset_id",b.model)
		g.set_meta("asset_name",template.name)
		g.set_meta("bridge_scale",fit.scale)
		g.set_meta("bridge_model_axis",fit.axis)
		g.set_meta("bridge_deck_level",fit.deck)
		CustomModel.populate_transform(self,g,template,fit.transform)
	else:
		BridgeAsset.populate(self,g,width,span.length(),BridgeAsset.style_for(horizontal))

func build(data: Dictionary) -> Node3D:
	spec = data
	warnings.clear()
	world = Node3D.new()
	world.name = "World"
	world.set_meta("world_name",str(spec.name))
	world.set_meta("terrain_shadow_span",Vector3(float(spec.terrain.size_x),absf(float(spec.terrain.height_scale)),float(spec.terrain.size_z)))
	var ground := group(world,"Terrain")
	var mat := material(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	var w := int(spec.terrain.width)
	var h := int(spec.terrain.height)
	for z in range(0,h-1,CHUNK):
		for x in range(0,w-1,CHUNK):
			terrain_chunk(ground,x,z,mini(x+CHUNK,w-1),mini(z+CHUNK,h-1),mat)
	finish_world(position_at(spec.spawn),float(spec.get("spawn_yaw",0)))
	return world

## Keep the authored travel width, not the vegetation clearance shoulder.
func footstep_road_segments() -> PackedVector3Array:
	var result:=PackedVector3Array()
	var size:=Vector2(float(spec.terrain.size_x),float(spec.terrain.size_z))
	for road in VegetationAsset.settings(spec).get("roads",[]):
		var radius:=float(road.width)*.5
		for i in range(1,road.points.size()):
			var a:=VegetationAsset.metres(road.points[i-1],size)
			var b:=VegetationAsset.metres(road.points[i],size)
			result.append(Vector3(a.x,radius,a.y))
			result.append(Vector3(b.x,radius,b.y))
	return result

func finish_world(spawn_position: Vector3,heading:float) -> void:
	preload("res://scripts/world_design.gd").apply(world,spec.get("game_design","ember-vale"))
	var footstep_roads:=footstep_road_segments()
	if not footstep_roads.is_empty(): world.set_meta("footstep_roads",footstep_roads)
	var buildings := group(world,"Buildings")
	for i in spec.buildings.size():
		building(buildings,spec.buildings[i],i+1)
	var bridges := group(world,"Bridges")
	for i in spec.bridges.size():
		bridge(bridges,spec.bridges[i],i+1)
	if not spec.get("assets",[]).is_empty():
		PlacementAsset.populate(self,group(world,"Assets"),spec.assets)
	if spec.has("water_level") or not spec.get("rivers",[]).is_empty() or not spec.get("water_bodies",[]).is_empty():
		WaterAsset.populate(self,group(world,"Water"),spec)
	if spec.has("vegetation") or spec.has("vegetation_zones"):
		VegetationAsset.populate(self,group(world,"Vegetation"),spec,spawn_position)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#527f9a")
	sky_mat.sky_horizon_color = Color("#c2d6d9")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c2d7e5")
	env.ambient_light_energy = .65
	env_node.environment = env
	attach(world,env_node,"Environment")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	attach(world,sun,"Sun")
	var player := CharacterBody3D.new()
	player.set_script(Walker)
	player.position = spawn_position+Vector3.UP*1.1
	player.rotation_degrees.y = heading
	player.floor_max_angle = deg_to_rad(50)
	player.floor_snap_length = .4
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .35
	capsule.height = 1.8
	col.shape = capsule
	col.name = "Capsule"
	player.add_child(col)
	var eyes := Camera3D.new()
	eyes.position.y = .65
	eyes.current = true
	eyes.far = 1500
	eyes.name = "Eyes"
	player.add_child(eyes)
	attach(world,player,"Player")
	col.owner = world
	eyes.owner = world
