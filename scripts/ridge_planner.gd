extends RefCounted
## Plan on the connected walkable component so even the first cell is reachable.
const Rules=preload("res://scripts/game_rules.gd")
var planner:=preload("res://scripts/horror_planner.gd").new()
var error:=""

func plan(world:Node3D,builder:RefCounted,settings:Dictionary={})->Dictionary:
	error=""
	var rules:=Rules.validated_mode("ridge",settings)
	var graph:=planner.build_graph(world,builder,rules)
	if graph.is_empty():
		error=planner.error
		return {}
	var pts:PackedVector3Array=graph.positions
	var result:={"rules":rules,"positions":pts,"edges":graph.edges,"uplinks":[],"veins":[],"drones":[]}
	if rules.has("rescue_seconds"): result.extraction=0
	var taken:=[0]
	var forward:Vector3=-world.get_node("Player").home.basis.z
	var right:=forward.cross(Vector3.UP)
	# A deposit close to spawn teaches mining.
	for group in ["veins","uplinks","drones"]:
		var count:int=Rules.Anchors.counts("ridge",rules)[group]
		for slot in count:
			var angle:=TAU*slot/float(count)
			if group=="uplinks": angle+=.55
			if group=="drones": angle+=1.3
			var radius:=minf(24,graph.step*9.0)
			if group=="veins": radius=4.8 if slot==0 else radius*.64
			if group=="drones": radius*=.8
			var goal:Vector3=pts[0]+(forward*cos(angle)+right*sin(angle))*radius
			var best:=-1
			var score:=INF
			for i in range(1,pts.size()):
				if i in taken or (group=="drones" and pts[i].distance_to(pts[0])<5.0): continue
				var sep:=10.0
				for key in taken: sep=minf(sep,pts[key].distance_to(pts[i]))
				if sep<2.6: continue
				var cost:=pts[i].distance_to(goal)+maxf(0,6.0-sep)*1.6
				if cost<score:
					best=i
					score=cost
			if best<0:
				error="Too little connected ground for Signal Ridge. Reduce stations or drones, or move the start."
				return {}
			taken.append(best)
			result[group].append(best)
	if not planner.place_anchors("ridge",result):
		error=planner.error
		return {}
	return result
