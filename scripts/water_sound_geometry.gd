extends RefCounted
## Coarse, bounded samples of *generated water*, not the whole terrain plane.
## One representative per horizontal cell; points remain within actual surfaces.
const GRID_LIMIT:=48
const FILL_BUDGET:=120000
const META:="water_audio_points"

static func add_point(cells:Dictionary,p:Vector3,spacing:float) -> void:
	if not p.is_finite(): return
	var key:=Vector2i(floori(p.x/spacing),floori(p.z/spacing))
	if not cells.has(key): cells[key]=p

static func collect(builder:RefCounted,water:Node3D,spec:Dictionary) -> void:
	var size:=Vector2(float(spec.terrain.size_x),float(spec.terrain.size_z))
	var spacing:=maxf(4.0,maxf(size.x,size.y)/float(GRID_LIMIT))
	var cells:Dictionary={}
	var budget:=FILL_BUDGET
	# River ribbon: already clipped, bank-checked and excludes skipped
	# sections; local basin mesh: authored rectangles. Prioritize local water.
	for surface in water.get_children():
		if not surface is MeshInstance3D or not surface.mesh is ArrayMesh: continue
		var arrays:Array=surface.mesh.surface_get_arrays(0)
		var vs:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for i in range(0,ix.size(),3):
			var a:Vector3=surface.transform*vs[ix[i]]
			var b:Vector3=surface.transform*vs[ix[i+1]]
			var c:Vector3=surface.transform*vs[ix[i+2]]
			add_point(cells,(a+b+c)/3.0,spacing)
			# Sample narrow/long ribbons even when no grid centre lies inside.
			if budget>0:
				for pair in [[a,b],[b,c],[c,a]]:
					if budget<=0: break
					var start:Vector3=pair[0]
					var end:Vector3=pair[1]
					var count:=clampi(ceili(Vector2(start.x-end.x,start.z-end.z).length()/spacing*2.0),1,mini(GRID_LIMIT*3,budget))
					budget-=count
					for j in count: add_point(cells,start.lerp(end,float(j)/float(count)),spacing)
			# Fill broad surfaces with points at interpolated elevations.
			var ab:=Vector2(b.x-a.x,b.z-a.z)
			var ac:=Vector2(c.x-a.x,c.z-a.z)
			var determinant:=ab.cross(ac)
			if budget<=0 or absf(determinant)<.000001: continue
			var low:=Vector2i(floori(minf(a.x,minf(b.x,c.x))/spacing),floori(minf(a.z,minf(b.z,c.z))/spacing))
			var high:=Vector2i(floori(maxf(a.x,maxf(b.x,c.x))/spacing),floori(maxf(a.z,maxf(b.z,c.z))/spacing))
			for z in range(low.y,high.y+1):
				if budget<=0: break
				for x in range(low.x,high.x+1):
					if budget<=0: break
					budget-=1
					var key:=Vector2i(x,z)
					if cells.has(key): continue
					var p:=(Vector2(key)+Vector2(.5,.5))*spacing
					var ap:=p-Vector2(a.x,a.z)
					var u:=ap.cross(ac)/determinant
					var v:=ab.cross(ap)/determinant
					if u>=0 and v>=0 and u+v<=1.0: add_point(cells,a+(b-a)*u+(c-a)*v,spacing)
	# A horizontal mesh may be entirely buried. Sample the FINAL terrain,
	# excluding dry land, missing GLB chunks and exact rim ray misses.
	if spec.has("water_level"):
		var level:=float(spec.water_level)
		var nx:=clampi(ceili(size.x/spacing),1,GRID_LIMIT)
		var nz:=clampi(ceili(size.y/spacing),1,GRID_LIMIT)
		for z in nz:
			for x in nx:
				var uv:=Vector2((x+.5)/nx,(z+.5)/nz)
				var h:float=builder.height_at(uv.x,uv.y)
				if is_finite(h) and h<level-.01:
					var p:=(uv-Vector2(.5,.5))*size
					add_point(cells,Vector3(p.x,level,p.y),spacing)
	water.set_meta(META,PackedVector3Array(cells.values()))
