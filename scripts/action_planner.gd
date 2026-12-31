extends RefCounted
## Deterministic encounter layout from the same bounded dry walkable graph as
## Horror. No new terrain, no current-player-dependent reroll on export.
const Rules=preload("res://scripts/game_rules.gd")
const GroundPlanner=preload("res://scripts/horror_planner.gd")
const ENEMY_LIMIT:=6
var error:=""
var planner:=GroundPlanner.new()

func plan(world: Node3D,builder: RefCounted,settings: Dictionary={}) -> Dictionary:
	settings=Rules.validated_mode("action",settings)
	error=""
	var graph:=planner.build_graph(world,builder,settings)
	if graph.is_empty():
		error=planner.error
		return {}
	var positions: PackedVector3Array=graph.positions
	var steps: PackedInt32Array=graph.depths
	var step: float=graph.step
	var origin:=positions[0]
	var candidates: Array[int]=[]
	for i in range(1,positions.size()):
		var distance:=positions[i].distance_to(origin)
		if steps[i]>=3 and distance>=maxf(5.0,step*2.0) and distance<=maxf(10.0,step*9.0):
			candidates.append(i)
	var spawns:=PackedInt32Array()
	for _i in int(settings.enemy_limit):
		var chosen:=-1
		var best:=-INF
		for i in candidates:
			var distance:=positions[i].distance_to(origin)
			var spread:=maxf(7.0,step*5.0)
			for other in spawns: spread=minf(spread,positions[i].distance_to(positions[other]))
			if spread<maxf(2.6,step*1.3): continue
			var score:=spread*1.5-absf(distance-clampf(step*6.0,8.0,16.0))*.5
			if score>best: best=score;chosen=i
		if chosen<0: break
		spawns.append(chosen)
		candidates.erase(chosen)
	if spawns.size()<mini(3,int(settings.enemy_limit)):
		error="Not enough connected dry space for an Action FPS encounter. Free Play remains available."
		return {}
	var pickups:=PackedInt32Array()
	# Two ammo caches and two medkits on reachable, distinct positions away
	# from initial enemies. Smaller arenas can use fewer if needed.
	for fraction in [.28,.58,.42,.76]:
		var chosen:=-1
		var best:=-INF
		var wanted:=clampf(step*6.0,8.0,16.0)*float(fraction)
		for i in range(1,positions.size()):
			if spawns.has(i) or pickups.has(i): continue
			var distance:=positions[i].distance_to(origin)
			if distance<1.6 or distance>maxf(12.0,step*8): continue
			var clearance:=maxf(3.0,step*2.0)
			for j in spawns: clearance=minf(clearance,positions[i].distance_to(positions[j]))
			for j in pickups: clearance=minf(clearance,positions[i].distance_to(positions[j]))
			if clearance<maxf(1.7,step*.8): continue
			var score:=clearance-absf(distance-wanted)*.8
			if score>best: chosen=i;best=score
		if chosen>=0: pickups.append(chosen)
	if pickups.size()<2:
		error="Not enough reachable space for supplies in Action FPS."
		return {}
	var ammo:=PackedInt32Array()
	var health:=PackedInt32Array()
	for i in pickups.size():
		if i<2: ammo.append(pickups[i])
		else: health.append(pickups[i])
	# Guarantee a medkit even on small valid encounters.
	if health.is_empty(): health.append(ammo[-1]);ammo.remove_at(ammo.size()-1)
	if 6+int(settings.start_reserve)+ammo.size()*8<spawns.size()*int(settings.enemy_hits):
		error="Not enough ammunition for these rules and reachable supplies. Increase reserve or reduce enemy count/hits in Game Modes."
		return {}
	var result:={"positions":positions,"edges":graph.edges,"enemies":spawns,"ammo":ammo,"health":health,"rules":settings,"navigation":planner.navigation_config()}
	if not planner.place_anchors("action",result):
		error=planner.error
		return {}
	return result
