extends RefCounted
## Deterministic survey points on dry connected terrain, and a coarse
## elevation/water map sampled from the actual imported ground geometry.
const Rules=preload("res://scripts/game_rules.gd")
const GroundPlanner=preload("res://scripts/horror_planner.gd")
const MAP_RES:=64
const SITE_COUNT:=4
var error:=""
var planner:=GroundPlanner.new()

func plan(world: Node3D,builder: RefCounted,settings: Dictionary={}) -> Dictionary:
	settings=Rules.validated_mode("exploration",settings)
	error=""
	var graph:=planner.build_graph(world,builder,settings)
	if graph.is_empty():
		error=planner.error
		return {}
	var pts: PackedVector3Array=graph.positions
	var step: float=graph.step
	var origin:=pts[0]
	var candidates: Array[int]=[]
	var low:=INF
	var high:=-INF
	for i in range(1,pts.size()):
		var d:=pts[i].distance_to(origin)
		if d<maxf(2.4,step*2) or d>maxf(12.0,step*14.0)*float(settings.survey_spread): continue
		candidates.append(i)
		low=minf(low,pts[i].y)
		high=maxf(high,pts[i].y)
	var chosen:=PackedInt32Array()
	var kinds:=["high","low","remote","spread","spread","spread"]
	for k in int(settings.station_count):
		var kind: String=kinds[k]
		var best:=-1
		var best_score:=-INF
		for i in candidates:
			var separation:=maxf(14.0,step*6.0)
			for other in chosen: separation=minf(separation,pts[i].distance_to(pts[other]))
			if separation<maxf(2.5,step*1.25): continue
			var height_score: float=(pts[i].y-low)/maxf(.01,high-low)
			var score: float
			match kind:
				"high": score=height_score*100.0+separation*.1
				"low": score=(1.0-height_score)*100.0+separation*.1
				"remote": score=pts[i].distance_to(origin)+separation*.15
				_: score=separation+pts[i].distance_to(origin)*.05
			if score>best_score:
				best=i
				best_score=score
		if best<0:
			error="Not enough reachable dry ground for the requested survey stations. Free Play remains available."
			return {}
		chosen.append(best)
		candidates.erase(best)
	var names:=PackedStringArray(["High ground","Low ground","Remote point","Field station","Field station 2","Field station 3"])
	names.resize(int(settings.station_count))
	if high-low<.25:
		names[0]="Elevation station A"
		names[1]="Elevation station B"
	var terrain_map:=build_map(builder,planner)
	if terrain_map.is_empty():
		error="Could not sample the imported ground for an exploration map."
		return {}
	var result:={"positions":pts,"edges":graph.edges,"sites":chosen,"names":names,"map_pixels":terrain_map.pixels,"map_resolution":MAP_RES,"map_size":planner.size,"map_min":terrain_map.low,"map_max":terrain_map.high,"rules":settings}
	if not planner.place_anchors("exploration",result):
		error=planner.error
		return {}
	return result

static func build_map(builder: RefCounted,planner: RefCounted,resolution:int=MAP_RES) -> Dictionary:
	var heights:=PackedFloat32Array()
	heights.resize(resolution*resolution)
	var water:=PackedByteArray()
	water.resize(resolution*resolution)
	var low:=INF
	var high:=-INF
	for z in resolution:
		for x in resolution:
			var uv:=Vector2((x+.5)/resolution,(z+.5)/resolution)
			var y: float=builder.height_at(uv.x,uv.y)
			var index:=z*resolution+x
			heights[index]=y
			if not is_finite(y): continue
			low=minf(low,y)
			high=maxf(high,y)
			var world_xz: Vector2=(uv-Vector2(.5,.5))*planner.size
			water[index]=0 if planner.dry(world_xz,y) else 1
	if not is_finite(low) or not is_finite(high): return {}
	var pixels:=PackedByteArray()
	pixels.resize(resolution*resolution*4)
	var span:=maxf(.01,high-low)
	for z in resolution:
		for x in resolution:
			var index:=z*resolution+x
			var y:=heights[index]
			var color:=Color("#24313c")
			if is_finite(y):
				var t:=clampf((y-low)/span,0,1)
				if water[index]==1:
					color=Color("#497f9a").lerp(Color("#6aaabc"),t)
				else:
					color=Color("#385d4b").lerp(Color("#bba67b"),t)
					# Sparse subtle topographic bands (not a navigation layer).
					var above:=heights[maxi(0,z-1)*resolution+x]
					var left:=heights[z*resolution+maxi(0,x-1)]
					if span>.25 and ((is_finite(above) and floorf((above-low)/span*10)!=floorf(t*10)) or (is_finite(left) and floorf((left-low)/span*10)!=floorf(t*10))):
						color=color.darkened(.16)
			pixels[index*4]=roundi(color.r*255)
			pixels[index*4+1]=roundi(color.g*255)
			pixels[index*4+2]=roundi(color.b*255)
			pixels[index*4+3]=255
	return {"pixels":pixels,"low":low,"high":high}
