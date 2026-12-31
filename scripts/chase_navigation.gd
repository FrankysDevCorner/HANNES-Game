extends RefCounted
## A shared, lazy extension of the initially connected mission graph.
## The frontier is ordered toward the player, with a fixed number of
## terrain/edge probes per update. No navmesh baking or terrain scans in play.
const DIRECTIONS: Array[Vector2i]=[Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),Vector2i(0,-1)]
const MAX_SLOPE:=.82
const EDGE_BUDGET:=3
const EDGE_USEC_BUDGET:=1500
const POP_BUDGET:=48
const RETARGET_INTERVAL:=.25
const MAX_NODES:=125000
const INVALID:=Vector2i(2147483647,2147483647)
var world: Node3D
var player: CharacterBody3D
var graph: AStar3D
var size: Vector2
var step: float
var origin: Vector2
var low: float
var high: float
var water_level: float
var wet_rects: Array
var wet_segments: Array
var terrain_rids: Dictionary={}
var decks:Array[Dictionary]=[]

# Only generated decks with their continuous, solid box count as support.
# Reconstruct the walking surface from the real scene, including its slope.
static func bridge_decks(root:Node3D)->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	var bridges:=root.get_node_or_null("Bridges")
	if bridges==null: return out
	for bridge in bridges.get_children():
		if bridge.get_meta("bridge_type","") not in ["timber","concrete","steel"]: continue
		var collider:=bridge.get_node_or_null("Deck/Body/Collision") as CollisionShape3D
		if collider==null or collider.disabled or not collider.shape is BoxShape3D: continue
		var t:=collider.global_transform
		var half:Vector3=collider.shape.size*.5
		var axis:=Vector2(t.basis.z.x,t.basis.z.z)
		var top:=t.origin+t.basis.y*half.y
		var span:=axis.length()*half.z
		if span<=0 or half.x<=.6: continue
		out.append({"center":Vector2(top.x,top.z),"axis":axis.normalized(),"span":span,"width":half.x-.6,"height":top.y,"slope":t.basis.z.y/axis.length()})
	return out

static func deck_height(surfaces:Array[Dictionary],p:Vector2)->float:
	for deck in surfaces:
		var rel:Vector2=p-deck.center
		var along:=rel.dot(deck.axis)
		if absf(along)<=deck.span and absf(rel.cross(deck.axis))<=deck.width:
			return deck.height+along*deck.slope
	return -INF
var cells: Dictionary={}
var coords: Array[Vector2i]=[]
var endpoints:Array[int]=[]
var points: Dictionary={}
# Every directed frontier edge is unique; pop removes it permanently.
var frontier: Dictionary={}
var heap: Array[Vector2]=[] # (squared distance, exact integer edge id)
var wanted:=INVALID
var request:=INVALID
var best_id:=-1
var best_distance:=INF
var timer:=0.0
var probe:=SphereShape3D.new()
var initialized:=false
var last_probes:=0
var total_probes:=0
var last_pops:=0
var total_extensions:=0

func configure(target_world:Node3D,actor:CharacterBody3D,initial_graph:AStar3D,mission:Dictionary)->void:
	graph=initial_graph
	var config:Dictionary=mission.get("navigation",{})
	if config.is_empty(): return
	world=target_world
	player=actor
	size=config.size
	step=float(config.step)
	origin=config.origin
	water_level=float(config.water_level)
	wet_rects=config.wet_rects
	wet_segments=config.wet_segments
	if config.get("use_decks",false): decks=bridge_decks(world)
	if step<=0 or size.x<=0 or size.y<=0: return
	var terrain:=world.get_node_or_null("Terrain")
	if terrain==null:return
	for body in terrain.find_children("*","StaticBody3D",true,false):
		terrain_rids[body.get_rid()]=true
	low=INF
	high=-INF
	for visual in terrain.find_children("*","MeshInstance3D",true,false):
		if visual.mesh==null:continue
		var bounds: AABB=visual.global_transform*visual.mesh.get_aabb()
		low=minf(low,bounds.position.y)
		high=maxf(high,bounds.end.y)
	if terrain_rids.is_empty() or not is_finite(low) or not is_finite(high):return
	probe.radius=.38
	var list:PackedVector3Array=mission.positions
	var grid_count:int=config.get("grid_count",list.size())
	for i in list.size():
		var c:=cell_at(list[i])
		coords.append(c)
		# Off-grid anchor endpoints are paths, not new frontier cells.
		if i>=grid_count:
			endpoints.append(i)
			continue
		cells[c]=i
		points[c]=list[i]
	for i in grid_count: add_frontier(i)
	initialized=true

func cell_at(p:Vector3)->Vector2i:
	return Vector2i(((Vector2(p.x,p.z)-origin)/step).round())

func centre(c:Vector2i)->Vector2:
	return origin+Vector2(c)*step

func inside(p:Vector2)->bool:
	return absf(p.x)<=size.x*.5-.55 and absf(p.y)<=size.y*.5-.55

func dry(p:Vector2,y:float)->bool:
	if y<water_level+.12:return false
	for rect in wet_rects:
		if rect.has_point(p):return false
	for seg in wet_segments:
		if seg.bounds.has_point(p) and Geometry2D.get_closest_point_to_segment(p,seg.a,seg.b).distance_squared_to(p)<=seg.radius*seg.radius:return false
	return true

func ground(p:Vector2)->Vector3:
	if not inside(p):return Vector3.INF
	var space:=world.get_world_3d().direct_space_state
	var query:=PhysicsRayQueryParameters3D.create(Vector3(p.x,high+2,p.y),Vector3(p.x,low-2,p.y),8)
	query.hit_back_faces=false
	var y:=deck_height(decks,p)
	if not is_finite(y):
		var hit:=space.intersect_ray(query)
		if hit.is_empty() or not terrain_rids.has(hit.rid):return Vector3.INF
		y=hit.position.y
		if not dry(p,y):return Vector3.INF
	elif y<water_level+.12: return Vector3.INF
	var shape:=PhysicsShapeQueryParameters3D.new()
	shape.shape=probe
	shape.collision_mask=1
	shape.exclude=[player.get_rid()]
	shape.transform=Transform3D(Basis.IDENTITY,Vector3(p.x,y+.75,p.y))
	if not space.intersect_shape(shape,1).is_empty():return Vector3.INF
	shape.transform.origin.y=y+1.35
	if not space.intersect_shape(shape,1).is_empty():return Vector3.INF
	return Vector3(p.x,y,p.y)

func sample(c:Vector2i)->Vector3:
	if not points.has(c):points[c]=ground(centre(c))
	return points[c]

func connected(a:Vector3,b:Vector3)->bool:
	var horizontal:=Vector2(b.x-a.x,b.z-a.z).length()
	if horizontal<.0001:return absf(a.y-b.y)<.2
	if absf(b.y-a.y)>horizontal*MAX_SLOPE:return false
	var previous:=a
	var parts:=ceili(horizontal/.65)
	for i in range(1,parts+1):
		var q:=a.lerp(b,float(i)/parts)
		var present:=b if i==parts else ground(Vector2(q.x,q.z))
		if not present.is_finite() or absf(present.y-previous.y)>horizontal/parts*MAX_SLOPE+.08:return false
		previous=present
	return true

# Short final approach also needs dry ground and support, not just eye-level
# line of sight. Limit queries to the actual small movement segment.
func safe_step(from:Vector3,to:Vector3)->bool:
	if not initialized:return true
	var a:=ground(Vector2(from.x,from.z))
	var b:=ground(Vector2(to.x,to.z))
	return a.is_finite() and b.is_finite() and connected(a,b) and absf(b.y-to.y)<.8

func add_frontier(id:int)->void:
	for d in DIRECTIONS.size():
		var c:=coords[id]+DIRECTIONS[d]
		if cells.has(c) or not inside(centre(c)) or (points.has(c) and not points[c].is_finite()):continue
		var edge:=id*4+d
		frontier[edge]=c
		if wanted!=INVALID:push(edge,c)

func precedes(a:Vector2,b:Vector2)->bool:
	return a.x<b.x or (a.x==b.x and a.y<b.y)

func push(edge:int,c:Vector2i)->void:
	var item:=Vector2(Vector2(c-wanted).length_squared(),float(edge))
	heap.append(item)
	var i:=heap.size()-1
	while i>0:
		var parent:=(i-1)/2
		if not precedes(item,heap[parent]):break
		heap[i]=heap[parent]
		i=parent
	heap[i]=item

func pop()->int:
	var out:=int(heap[0].y)
	var tail:Vector2=heap.pop_back()
	if heap.is_empty():return out
	var i:=0
	while i*2+1<heap.size():
		var child:=i*2+1
		if child+1<heap.size() and precedes(heap[child+1],heap[child]):child+=1
		if not precedes(heap[child],tail):break
		heap[i]=heap[child]
		i=child
	heap[i]=tail
	return out

func closest(p:Vector3)->int:
	if not initialized:return graph.get_closest_point(p)
	var c:=cell_at(p)
	var best:=-1
	var distance:=INF
	for z in range(-1,2):
		for x in range(-1,2):
			var k:=c+Vector2i(x,z)
			if not cells.has(k):continue
			var id:int=cells[k]
			var score:=graph.get_point_position(id).distance_squared_to(p)
			if score<distance:distance=score;best=id
	for id in endpoints:
		var score:=graph.get_point_position(id).distance_squared_to(p)
		if score<minf(distance,step*step*2.0):
			best=id
			distance=score
	return best if best>=0 else graph.get_closest_point(p)

# For water/obstacles use the nearest reachable land already discovered.
# An unreachable island may be searched progressively, but no frame can
# consume more than the edge budget, and failed edges are never retried.
func retarget(c:Vector2i,foot:Vector3)->void:
	request=c
	timer=RETARGET_INTERVAL
	wanted=INVALID
	heap.clear()
	best_id=closest(foot)
	best_distance=INF
	if not inside(Vector2(foot.x,foot.z)):return
	# Snap only to nearby walkable cells. Do not explore the whole map
	# when the player is swimming or standing outside the terrain.
	var distance:=INF
	if inside(centre(c)) and sample(c).is_finite():wanted=c
	for z in range(-1,2) if wanted==INVALID else []:
		for x in range(-1,2):
			var candidate:=c+Vector2i(x,z)
			if candidate==c:continue
			if not inside(centre(candidate)):continue
			var p:=sample(candidate)
			if not p.is_finite():continue
			var score:=Vector2(p.x-foot.x,p.z-foot.z).length_squared()
			if score<distance:
				distance=score
				wanted=candidate
	if wanted==INVALID:return
	if cells.has(wanted):
		best_id=int(cells[wanted])
		best_distance=0.0
		return
	# C++ nearest only when the target cell changes, not per zombie/frame.
	best_id=graph.get_closest_point(Vector3(centre(wanted).x,foot.y,centre(wanted).y))
	best_distance=Vector2(coords[best_id]-wanted).length_squared()
	for edge in frontier:push(int(edge),frontier[edge])

func advance(foot:Vector3,delta:float)->int:
	last_probes=0
	last_pops=0
	if not initialized:return graph.get_closest_point(foot)
	timer=maxf(0.0,timer-delta)
	var c:=cell_at(foot)
	if request==INVALID or (c!=request and timer<=0.0):
		retarget(c,foot)
	# If the player remains inside the initial or expanded graph, there is
	# no background expansion. Old mission geometry is left unchanged.
	if wanted==INVALID or best_distance<=0.0:return best_id
	var began:=Time.get_ticks_usec()
	while last_probes<EDGE_BUDGET and last_pops<POP_BUDGET and not heap.is_empty() and coords.size()<MAX_NODES:
		if last_probes>0 and Time.get_ticks_usec()-began>EDGE_USEC_BUDGET:break
		var edge:=pop()
		last_pops+=1
		if not frontier.has(edge):continue
		var next:Vector2i=frontier[edge]
		frontier.erase(edge)
		var from:=edge/4
		var known:int=cells.get(next,-1)
		if known>=0 and graph.are_points_connected(from,known):continue
		last_probes+=1
		total_probes+=1
		var a:=graph.get_point_position(from)
		var b:=sample(next)
		if not b.is_finite() or not connected(a,b):continue
		if known<0:
			known=coords.size()
			cells[next]=known
			coords.append(next)
			graph.add_point(known,b)
			graph.connect_points(from,known)
			total_extensions+=1
			add_frontier(known)
		else: graph.connect_points(from,known)
		var distance:=Vector2(next-wanted).length_squared()
		if distance<best_distance:
			best_id=known
			best_distance=distance
		if best_distance<=0.0:break
	return best_id
