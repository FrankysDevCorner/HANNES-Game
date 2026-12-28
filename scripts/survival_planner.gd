extends RefCounted
## Deterministic camp and supplies on the same connected dry ground used by
## the other mission planners. No changes to the underlying Free Play world.
const Rules=preload("res://scripts/game_rules.gd")
const GroundPlanner=preload("res://scripts/horror_planner.gd")
const WOOD_COUNT:=3
const FOOD_COUNT:=4
const WATER_COUNT:=4
var error:=""

func plan(world: Node3D,builder: RefCounted,settings: Dictionary={}) -> Dictionary:
	settings=Rules.validated_mode("survival",settings)
	error=""
	var planner:=GroundPlanner.new()
	var graph:=planner.build_graph(world,builder)
	if graph.is_empty():
		error=planner.error
		return {}
	var pts: PackedVector3Array=graph.positions
	var step: float=graph.step
	var origin:=pts[0]
	var occupied:=PackedInt32Array([0])
	# The destination and all supplies are on the connected component of
	# the spawn; choose distinct locations with spacing across that area.
	var camp:=choose(pts,occupied,origin,clampf(step*5.0,6.0,15.0),maxf(2.0,step*1.1),maxf(12.0,step*8.0))
	if camp<0:
		error="No suitable connected dry camp site near the Free Play spawn."
		return {}
	occupied.append(camp)
	var wood:=PackedInt32Array()
	var food:=PackedInt32Array()
	var water:=PackedInt32Array()
	# Interleave resource types so there are reachable mixed supplies at
	# several distances, rather than concentrating a type on one side.
	var kinds: Array[String]=["water","food","wood","wood","food","water","wood","water","food","food","water"]
	var target_distances: Array[float]=[.32,.42,.55,.72,.68,.85,.85,.55,.95,1.05,1.10]
	# At least the original four of each, plus sufficient supplies for the
	# selected duration/drains and one extra unit of margin.
	var counts: Dictionary={"wood":int(settings.wood_required),"food":maxi(FOOD_COUNT,ceili((float(settings.duration)*float(settings.food_drain)-70.0)/35.0)+1),"water":maxi(WATER_COUNT,ceili((float(settings.duration)*float(settings.water_drain)-65.0)/40.0)+1)}
	var placed: Dictionary={"wood":0,"food":0,"water":0}
	var selected: Array[String]=[]
	var distances: Array[float]=[]
	for i in kinds.size():
		var kind: String=kinds[i]
		if placed[kind]>=counts[kind]: continue
		placed[kind]+=1
		selected.append(kind)
		distances.append(target_distances[i])
	while placed!=counts:
		for kind in ["wood","food","water"]:
			if placed[kind]>=counts[kind]: continue
			placed[kind]+=1
			selected.append(kind)
			distances.append(1.0+.12*float(placed[kind]%3))
	kinds=selected
	target_distances=distances
	for i in kinds.size():
		var desired:=clampf(step*5.0,6.0,15.0)*target_distances[i]
		var index:=choose(pts,occupied,origin,desired,maxf(1.7,step*.8),maxf(13.0,step*9.0))
		if index<0:
			error="Not enough reachable dry ground for the camp and all survival supplies. Free Play remains available."
			return {}
		occupied.append(index)
		match kinds[i]:
			"wood": wood.append(index)
			"food": food.append(index)
			"water": water.append(index)
	return {"positions":pts,"edges":graph.edges,"camp":camp,"wood":wood,"food":food,"water":water,"rules":settings}

func choose(pts: PackedVector3Array,used: PackedInt32Array,origin: Vector3,wanted: float,clearance: float,radius: float) -> int:
	var chosen:=-1
	var best:=-INF
	for i in range(1,pts.size()):
		if used.has(i): continue
		var distance:=pts[i].distance_to(origin)
		if distance<clearance or distance>radius: continue
		var separation:=maxf(clearance*3.0,4.0)
		for j in used: separation=minf(separation,pts[i].distance_to(pts[j]))
		if separation<clearance: continue
		var score:=separation*.85-absf(distance-wanted)*1.3
		if score>best:
			best=score
			chosen=i
	return chosen
