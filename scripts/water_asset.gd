extends RefCounted
const WaterSounds=preload("res://scripts/water_sound_geometry.gd")
## Static visual water only. No collision, scripts, triggers or simulation.
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(.10,.43,.57,.67)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = .28
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func populate(builder: RefCounted, parent: Node3D, spec: Dictionary) -> void:
	var mat := material()
	if spec.has("water_level"):
		var plane := PlaneMesh.new()
		plane.size = Vector2(float(spec.terrain.size_x),float(spec.terrain.size_z))
		plane.material = mat
		var surface := MeshInstance3D.new()
		surface.mesh = plane
		surface.position.y = float(spec.water_level)
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		builder.attach(parent,surface,"WaterLevel")
	for i in spec.get("water_bodies",[]).size():
		basin(builder,parent,spec.water_bodies[i],i+1,mat,spec)
	for i in spec.get("rivers",[]).size():
		var river: Dictionary = spec.rivers[i]
		ribbon(builder,parent,river,i+1,mat,spec)
	WaterSounds.collect(builder,parent,spec)

static func ground(builder: RefCounted, p: Vector2, size: Vector2) -> float:
	var uv := p/size+Vector2(.5,.5)
	if uv.x<0 or uv.x>1 or uv.y<0 or uv.y>1:
		return NAN
	var height: float = builder.height_at(uv.x,uv.y)
	if not is_finite(height) and (uv.x==0.0 or uv.x==1.0 or uv.y==0.0 or uv.y==1.0):
		# Retry just inside the original footprint when an exact rim ray
		# misses due to collider precision. Never sample outside the map.
		var inset := uv.clamp(Vector2(.000001,.000001),Vector2(.999999,.999999))
		height=builder.height_at(inset.x,inset.y)
	return height

## Continue a terminal cross-section past the boundary so both banks meet
## the actual terrain edge. Use only a boundary with an outward component.
static func edge_extension(p: Vector2, tangent: Vector2, half_width: float, size: Vector2) -> float:
	var tolerance := maxf(size.x,size.y)*0.0000001
	var length := INF
	var limit := size*.5
	if (p.x<=-limit.x+tolerance and tangent.x< -0.0000001) or (p.x>=limit.x-tolerance and tangent.x>0.0000001):
		length=minf(length,half_width*absf(tangent.y/tangent.x))
	if (p.y<=-limit.y+tolerance and tangent.y< -0.0000001) or (p.y>=limit.y-tolerance and tangent.y>0.0000001):
		length=minf(length,half_width*absf(tangent.x/tangent.y))
	return minf(length,size.length()+half_width) if is_finite(length) else 0.0

## Sutherland–Hodgman clip in horizontal world coordinates. Interpolate the
## elevation at each intersection; do not simply clamp individual bank vertices.
static func clip_triangle(triangle: Array[Vector3],size: Vector2,verts: PackedVector3Array,indices: PackedInt32Array) -> void:
	var polygon: Array[Vector3] = triangle
	for edge in [Vector3(0,-size.x*.5,1),Vector3(0,size.x*.5,-1),Vector3(2,-size.y*.5,1),Vector3(2,size.y*.5,-1)]:
		if polygon.is_empty():
			return
		var axis := int(edge.x)
		var bound: float = edge.y
		var sign_value: float = edge.z
		var next: Array[Vector3] = []
		var a: Vector3 = polygon[-1]
		var inside_a := sign_value*(a[axis]-bound)>=0.0
		for b in polygon:
			var inside_b := sign_value*(b[axis]-bound)>=0.0
			if inside_a!=inside_b:
				var q := a.lerp(b,(bound-a[axis])/(b[axis]-a[axis]))
				q[axis]=bound
				next.append(q)
			if inside_b:
				next.append(b)
			a=b
			inside_a=inside_b
		polygon=next
	for i in range(1,polygon.size()-1):
		var a: Vector3 = polygon[0]
		var b: Vector3 = polygon[i]
		var c: Vector3 = polygon[i+1]
		var area := (b.x-a.x)*(c.z-a.z)-(b.z-a.z)*(c.x-a.x)
		if absf(area)<0.000000001:
			continue
		var start := verts.size()
		for q in [a,b,c]:
			verts.append(Vector3(clampf(q.x,-size.x*.5,size.x*.5),q.y,clampf(q.z,-size.y*.5,size.y*.5)))
		indices.append_array(PackedInt32Array([start,start+1,start+2]))

static func section(p: Vector2,side: Vector2,half_width: float,level: float) -> Array[Vector3]:
	var left := p-side*half_width
	var right := p+side*half_width
	return [Vector3(left.x,level,left.y),Vector3(right.x,level,right.y)]

static func connect_sections(a: Array[Vector3],b: Array[Vector3],size: Vector2,verts: PackedVector3Array,indices: PackedInt32Array) -> void:
	clip_triangle([a[0],b[0],a[1]],size,verts,indices)
	clip_triangle([a[1],b[0],b[1]],size,verts,indices)

static func ribbon(builder: RefCounted,parent: Node3D,river: Dictionary,idx: int,mat: Material,spec: Dictionary) -> void:
	var size := Vector2(float(spec.terrain.size_x),float(spec.terrain.size_z))
	var path := PackedVector2Array()
	for p in river.points:
		path.append((Vector2(float(p[0]),float(p[1]))-Vector2(.5,.5))*size)
	var reach := float(river.width)*.5+float(river.shoulder)
	var half_width := float(river.width)*.5+float(river.shoulder)*.5
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var previous: Array[Vector3] = []
	var start_cap: Array[Vector3] = []
	for i in path.size():
		var p := path[i]
		var tangent := (path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		if tangent.length_squared()<.5:
			previous=[]
			continue
		var side := Vector2(-tangent.y,tangent.x)
		var bed := ground(builder,p,size)
		if not is_finite(bed):
			previous=[]
			continue
		var level := bed+float(river.depth)
		# Cap against sampled banks on the final imported terrain. An absent
		# bank (e.g. at map boundary) does not impose a fictitious ground height.
		for sign_value in [-1,1]:
			var bank := ground(builder,p+side*reach*float(sign_value),size)
			if is_finite(bank):
				level=minf(level,bed+(bank-bed)*.8)
		if level<=bed+.0001 or (spec.has("water_level") and level<=float(spec.water_level)+.001):
			previous=[]
			continue
		var current := section(p,side,half_width,level)
		if i==0:
			var distance := edge_extension(p,-tangent,half_width,size)
			if distance>0.0:
				start_cap=section(p-tangent*distance,side,half_width,level)
		if not previous.is_empty():
			if i==1 and not start_cap.is_empty():
				connect_sections(start_cap,previous,size,verts,indices)
			connect_sections(previous,current,size,verts,indices)
		if not previous.is_empty() and i==path.size()-1:
			var distance := edge_extension(p,tangent,half_width,size)
			if distance>0.0:
				connect_sections(current,section(p+tangent*distance,side,half_width,level),size,verts,indices)
		previous=current
	if indices.is_empty():
		builder.warnings.append("River %d skipped: no suitable water surface above the final channel."%idx)
		return
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,mat)
	var surface := MeshInstance3D.new()
	surface.mesh=mesh
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	builder.attach(parent,surface,"River_%02d"%idx)

## The Studio defines a bounded, non-overlapping set of surface rectangles.
## One editable static ArrayMesh per body; all vertices share its local Y=0.
static func basin(builder: RefCounted,parent: Node3D,body: Dictionary,idx: int,mat: Material,spec: Dictionary) -> void:
	var level := float(body.level)
	if spec.has("water_level") and level <= float(spec.water_level)+.001:
		return
	var size := Vector2(float(spec.terrain.size_x),float(spec.terrain.size_z))
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for rect in body.rects:
		var a := (Vector2(float(rect[0]),float(rect[1]))-Vector2(.5,.5))*size
		var b := (Vector2(float(rect[2]),float(rect[3]))-Vector2(.5,.5))*size
		var start := verts.size()
		verts.append_array(PackedVector3Array([Vector3(a.x,0,a.y),Vector3(b.x,0,a.y),Vector3(b.x,0,b.y),Vector3(a.x,0,b.y)]))
		indices.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,mat)
	var surface := MeshInstance3D.new()
	surface.mesh=mesh
	surface.position.y=level
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	builder.attach(parent,surface,"WaterBody_%02d"%idx)
