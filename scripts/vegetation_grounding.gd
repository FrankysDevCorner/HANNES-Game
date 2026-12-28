extends RefCounted
## R39: compute a small set of real basal mesh vertices once per model.
## Fit the scaled, Y-rotated base to actual terrain during scattering only.
## Neither the renderer nor the per-frame game loop samples the terrain.
const DIRECTIONS: Array[Vector2] = [
	Vector2(1,0),Vector2(-1,0),Vector2(0,1),Vector2(0,-1),
	Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)
]

static func profile(model: Dictionary) -> Dictionary:
	if model.has("ground_support"): return model.ground_support
	# Imported node transforms matter: mesh-space or rotated AABB corners
	# are not necessarily real points of contact.
	var lower:=INF
	var upper:=-INF
	var vertices:=PackedVector3Array()
	for record in model.records:
		var mesh: Mesh=record.mesh
		var transform: Transform3D=record.transform
		for surface in mesh.get_surface_count():
			var points: PackedVector3Array=mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in points:
				var p:=transform*vertex
				lower=minf(lower,p.y)
				upper=maxf(upper,p.y)
				vertices.append(p)
	if vertices.is_empty(): return {}
	var height:=upper-lower
	var band:=clampf(height*.05,.008,.12)
	var lowest:=vertices[0]
	var extremes:=PackedVector3Array()
	extremes.resize(DIRECTIONS.size())
	var scores:=PackedFloat32Array()
	scores.resize(DIRECTIONS.size())
	scores.fill(-INF)
	for p in vertices:
		if p.y<lowest.y: lowest=p
		if p.y>lower+band: continue
		for i in DIRECTIONS.size():
			var score:=Vector2(p.x,p.z).dot(DIRECTIONS[i])
			if score>scores[i] or (is_equal_approx(score,scores[i]) and p.y<extremes[i].y):
				scores[i]=score
				extremes[i]=p
	var samples:=PackedVector3Array([lowest])
	for p in extremes:
		var unique:=true
		for q in samples:
			if p.is_equal_approx(q):
				unique=false
				break
		if unique: samples.append(p)
	var result:={"points":samples,"height":height,"base_y":lower}
	model["ground_support"]=result
	return result

static func procedural_trunk() -> Dictionary:
	var points:=PackedVector3Array([Vector3.ZERO])
	# Matches the existing upright procedural conifer's 0.19 m trunk.
	for i in 7:
		var angle:=TAU*float(i)/7.0
		points.append(Vector3(cos(angle)*.19,0,sin(angle)*.19))
	return {"points":points,"height":5.25,"base_y":0.0}

# Evaluate the local basal surface against the actual terrain. A broad root
# or stone is set down to its low-side support rather than balancing at the
# canopy/AABB centre. A shallow embed removes precision cracks. Reject
# unsupported cliffs/holes or excessive burial; keep the existing centre mask,
# path, shoreline, slope and spawn filters.
static func fit(builder: RefCounted,p: Vector2,size: Vector2,center_height: float,scale_value: float,yaw: float,support: Dictionary,water_level: float,low_cover: bool=false) -> float:
	if support.is_empty() or not is_finite(center_height): return NAN
	var basis:=Basis(Vector3.UP,yaw)
	var lowest:=INF
	var highest:=-INF
	var threshold:=water_level+(.03 if low_cover else .3)
	for sample in support.points:
		var offset:=basis*Vector3(sample)*scale_value
		var uv:=(p+Vector2(offset.x,offset.z))/size+Vector2(.5,.5)
		if uv.x<0 or uv.x>1 or uv.y<0 or uv.y>1: return NAN
		var h:float=builder.height_at(uv.x,uv.y)
		if not is_finite(h) or h<threshold: return NAN
		var origin:=h-offset.y
		lowest=minf(lowest,origin)
		highest=maxf(highest,origin)
	if not is_finite(lowest): return NAN
	# A narrow trunk off the canopy centre may sit higher or lower than
	# the pivot sample. Do not force it back to the canopy centre.
	var height:float=maxf(.01,float(support.height)*scale_value)
	var embed:=minf(.018 if low_cover else .035,height*.035)
	if highest-lowest+embed>maxf(.10,height*.60): return NAN
	return lowest-embed
