extends RefCounted
## Fit static bridge artwork to the existing sloped anchor frame. No generated
## invisible deck: the model's real triangles provide walking/collision geometry.
const STATIONS := [0.005,0.125,0.25,0.375,0.5,0.625,0.75,0.875,0.995]
const DECK_TOLERANCE := .20

static func fit(template: Dictionary, width: float, length: float, axis: String, deck: Variant = null) -> Dictionary:
	var footprint: Vector2 = template.footprint
	var use_x := axis=="X" or (axis=="Auto" and footprint.x>footprint.y)
	# Positive X or Z points from the first anchor to the second.
	var orientation := Basis(Vector3.UP,-PI*.5) if use_x else Basis.IDENTITY
	var faces := PackedVector3Array()
	var lower := Vector3(INF,INF,INF)
	var upper := Vector3(-INF,-INF,-INF)
	# Use actual transformed vertices, rather than a conservative transformed
	# mesh AABB, so the ends of the artwork meet the anchor stations.
	for r in template.records:
		var t: Transform3D = r.transform
		var mesh: Mesh = r.mesh
		for v in mesh.get_faces():
			var p := orientation*(t*v)
			faces.append(p)
			lower=lower.min(p)
			upper=upper.max(p)
	var size := upper-lower
	if faces.is_empty() or not size.is_finite() or size.x<.01 or size.z<.01:
		return {"error":"Model has no usable bridge footprint."}
	var center := (lower+upper)*.5
	var stations: PackedFloat32Array = []
	var hits: Array = []
	for fraction in STATIONS:
		stations.append(lerpf(lower.z,upper.z,fraction))
		hits.append([])
	for i in range(0,faces.size(),3):
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		if center.x<minf(a.x,minf(b.x,c.x))-.00001 or center.x>maxf(a.x,maxf(b.x,c.x))+.00001:
			continue
		var z_min := minf(a.z,minf(b.z,c.z))
		var z_max := maxf(a.z,maxf(b.z,c.z))
		var denominator := (b.z-c.z)*(a.x-c.x)+(c.x-b.x)*(a.z-c.z)
		# Vertical faces (rails, sides) do not provide a deck surface.
		if absf(denominator)<.00000001:
			continue
		for j in stations.size():
			var z := stations[j]
			if z<z_min-.00001 or z>z_max+.00001:
				continue
			var u := ((b.z-c.z)*(center.x-c.x)+(c.x-b.x)*(z-c.z))/denominator
			var v := ((c.z-a.z)*(center.x-c.x)+(a.x-c.x)*(z-c.z))/denominator
			var w := 1.0-u-v
			if u>=-.00001 and v>=-.00001 and w>=-.00001:
				var y := u*a.y+v*b.y+w*c.y
				hits[j].append(y)
	for station in hits:
		if station.is_empty():
			return {"error":"No continuous centre deck. Check the bridge length axis or model geometry."}
	var deck_y: float
	if deck==null:
		# Use the top centre surface at the ends. Covered bridges can select
		# their actual floor height manually instead of the roof surface.
		deck_y=(float(hits[0].max())+float(hits[-1].max()))*.5
	else:
		deck_y=lerpf(lower.y,upper.y,float(deck))
	for station in hits:
		var nearest := INF
		for y in station:
			nearest=minf(nearest,absf(float(y)-deck_y))
		if nearest>DECK_TOLERANCE:
			return {"error":"No level centre deck near the chosen height. Adjust Deck alignment or use a straight bridge model."}
	var scale := Vector3(width/size.x,1.0,length/size.z)
	var anchor := Vector3(center.x,deck_y,center.z)
	var transform := Transform3D(Basis.from_scale(scale)*orientation,-scale*anchor)
	return {"transform":transform,"scale":scale,"axis":"X" if use_x else "Z","deck":(deck_y-lower.y)/size.y if size.y>.00001 else 0.0}
