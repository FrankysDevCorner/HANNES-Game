extends RefCounted
## Bounded, deterministic connected ground graph. This is a prototype
## footpath planner, not a general navigation mesh or bridge pathfinder.
const Navigation=preload("res://scripts/chase_navigation.gd")
var decks:Array[Dictionary]=[]
const Rules=preload("res://scripts/game_rules.gd")
const DIRECTIONS := [Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0),Vector2i(0,-1)]
const RADIUS := 17
const MAX_SLOPE := .82
var builder: RefCounted
var world: Node3D
var spec: Dictionary
var size: Vector2
var step: float
var start: Vector2
var space: PhysicsDirectSpaceState3D
var probe: SphereShape3D
var exclude: Array[RID]=[]
var wet_rects: Array[Rect2]=[]
var wet_segments: Array[Dictionary]=[]
var samples: Dictionary={}
var water_level: float
var error := ""
# A panel owns one planner while Free Play is frozen. Only reuse the grid
# for changes that keep the same start. Gameplay always uses a new planner.
var cache_enabled:=false
var cached_graph:Dictionary={}
var cached_origin:Vector2
var cached_manual:=false
var cached_decks:=false

func dry(p: Vector2,y: float) -> bool:
	if y<water_level+.12: return false
	for rect in wet_rects:
		if rect.has_point(p): return false
	for seg in wet_segments:
		if seg.bounds.has_point(p) and Geometry2D.get_closest_point_to_segment(p,seg.a,seg.b).distance_squared_to(p)<=seg.radius*seg.radius:
			return false
	return true

func point(p: Vector2) -> Vector3:
	if absf(p.x)>size.x*.5-.55 or absf(p.y)>size.y*.5-.55: return Vector3.INF
	var uv:=p/size+Vector2(.5,.5)
	var y:=Navigation.deck_height(decks,p)
	if not is_finite(y):
		y=builder.height_at(uv.x,uv.y)
		if not is_finite(y) or not dry(p,y): return Vector3.INF
	elif y<water_level+.12: return Vector3.INF
	# Footprint and headroom on actual geometry. Ignore the player, not props.
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=probe
	query.collision_mask=1
	query.exclude=exclude
	query.transform=Transform3D(Basis.IDENTITY,Vector3(p.x,y+.75,p.y))
	if not space.intersect_shape(query,1).is_empty(): return Vector3.INF
	query.transform.origin.y=y+1.35
	if not space.intersect_shape(query,1).is_empty(): return Vector3.INF
	return Vector3(p.x,y,p.y)

func grid_point(cell: Vector2i) -> Vector3:
	if not samples.has(cell): samples[cell]=point(start+Vector2(cell)*step)
	return samples[cell]

func connected(a: Vector3,b: Vector3) -> bool:
	var horizontal:=Vector2(b.x-a.x,b.z-a.z).length()
	if absf(b.y-a.y)>horizontal*MAX_SLOPE: return false
	# Sub-metre support tests avoid leaping across narrow channels/objects.
	var previous:=a
	var parts:=ceili(horizontal/.65)
	for i in range(1,parts+1):
		var q:=a.lerp(b,float(i)/float(parts))
		var current:=b if i==parts else point(Vector2(q.x,q.z))
		if not current.is_finite() or absf(current.y-previous.y)>horizontal/parts*MAX_SLOPE+.08:
			return false
		previous=current
	return true

func build_graph(target_world: Node3D,terrain_builder: RefCounted,settings:Dictionary={}) -> Dictionary:
	error=""
	world=target_world
	builder=terrain_builder
	spec=builder.spec
	size=Vector2(float(spec.terrain.size_x),float(spec.terrain.size_z))
	step=clampf(minf(size.x,size.y)/28.0,.8,3.0)
	var player: CharacterBody3D=world.get_node("Player")
	var home: Transform3D=player.home
	start=Vector2(home.origin.x,home.origin.z)
	var pins:Dictionary=settings.get("anchors",{})
	if pins.has("start"): start=Rules.Anchors.offset(pins.start,size)
	var requested:=start
	# Preserve legacy auto-only missions. Authored placements may cross
	# the river where a generated bridge actually exists.
	var use_decks:bool=not pins.is_empty() and not spec.get("bridges",[]).is_empty()
	if use_decks: decks=Navigation.bridge_decks(world)
	else: decks.clear()
	space=world.get_world_3d().direct_space_state
	if cache_enabled and not cached_graph.is_empty() and cached_origin==start and cached_manual==pins.has("start") and cached_decks==use_decks:
		start=Vector2(cached_graph.positions[0].x,cached_graph.positions[0].z)
		return cached_graph
	probe=SphereShape3D.new()
	probe.radius=.38
	exclude=[player.get_rid()]
	samples.clear()
	wet_rects.clear()
	wet_segments.clear()
	water_level=float(spec.get("water_level",-INF))
	for body in spec.get("water_bodies",[]):
		for r in body.rects:
			wet_rects.append(Rect2((Vector2(float(r[0]),float(r[1]))-Vector2(.5,.5))*size,Vector2(float(r[2])-float(r[0]),float(r[3])-float(r[1]))*size).grow(.45))
	for river in spec.get("rivers",[]):
		var radius:=float(river.width)*.5+float(river.shoulder)*.5+.45
		for i in range(1,river.points.size()):
			var a: Array=river.points[i-1]
			var b: Array=river.points[i]
			var from: Vector2=(Vector2(float(a[0]),float(a[1]))-Vector2(.5,.5))*size
			var to: Vector2=(Vector2(float(b[0]),float(b[1]))-Vector2(.5,.5))*size
			wet_segments.append({"a":from,"b":to,"radius":radius,"bounds":Rect2(from,Vector2.ZERO).expand(to).grow(radius)})
	# Studio's Free Play spawn may be a river or a bridge. Find a dry
	# nearby mission-only spawn; never change the Free Play snapshot.
	var origin:=point(start)
	if not origin.is_finite() and pins.has("start"):
		error="Player start needs dry, unobstructed ground inside the map."
		return {}
	if not origin.is_finite():
		var original:=start
		for radius in [step,step*2.0,step*4.0,step*7.0,step*11.0,minf(size.x,size.y)*.35]:
			for i in 16:
				var angle:=TAU*float(i)/16.0
				var candidate:=original+Vector2(cos(angle),sin(angle))*float(radius)
				var found:=point(candidate)
				if found.is_finite():
					start=candidate
					origin=found
					break
			if origin.is_finite(): break
	if not origin.is_finite():
		error="No dry, unobstructed mission start near the Free Play spawn."
		return {}
	samples[Vector2i.ZERO]=origin
	var cells: Array[Vector2i]=[Vector2i.ZERO]
	var ids: Dictionary={Vector2i.ZERO:0}
	var positions:=PackedVector3Array([origin])
	var parents:=PackedInt32Array([-1])
	var depths:=PackedInt32Array([0])
	var edges:=PackedInt32Array()
	var head:=0
	while head<cells.size():
		var cell:=cells[head]
		var a:=positions[head]
		for offset in DIRECTIONS:
			var next: Vector2i=cell+offset
			if absi(next.x)>RADIUS or absi(next.y)>RADIUS: continue
			# Test each undirected existing edge just once.
			if ids.has(next) and int(ids[next])<=head: continue
			var b:=grid_point(next)
			if not b.is_finite() or not connected(a,b): continue
			var idx: int=ids.get(next,-1)
			if idx<0:
				idx=positions.size()
				ids[next]=idx
				cells.append(next)
				positions.append(b)
				parents.append(head)
				depths.append(depths[head]+1)
			edges.append(head)
			edges.append(idx)
		head+=1
	var ground:={"positions":positions,"edges":edges,"parents":parents,"depths":depths,"step":step}
	if cache_enabled:
		cached_origin=requested
		cached_manual=pins.has("start")
		cached_decks=use_decks
		cached_graph=ground
	return ground

# Only immutable, scaled terrain constraints are exported. The local
# mission graph stays small; a runtime frontier can extend it when needed.
func navigation_config()->Dictionary:
	var config:={"size":size,"step":step,"origin":start,"water_level":water_level,"wet_rects":wet_rects.duplicate(true),"wet_segments":wet_segments.duplicate(true)}
	if not decks.is_empty(): config.use_decks=true
	return config

func plan(target_world: Node3D,terrain_builder: RefCounted,settings: Dictionary={}) -> Dictionary:
	settings=Rules.validated_mode("horror",settings)
	var ground:=build_graph(target_world,terrain_builder,settings)
	if ground.is_empty(): return {}
	var positions: PackedVector3Array=ground.positions
	var edges: PackedInt32Array=ground.edges
	var depths: PackedInt32Array=ground.depths
	var parents: PackedInt32Array=ground.parents
	var origin:=positions[0]
	# Pick a mission at moderate walking distance, not just a far-away
	# Euclidean point. At least six graph steps make a meaningful round trip.
	var relay:=-1
	var best:=-INF
	var target_steps:=int(clampf(float(settings.relay_distance)/step,8,18))
	for i in positions.size():
		var distance:=Vector2(positions[i].x-origin.x,positions[i].z-origin.z).length()
		if depths[i]<6 or distance<maxf(4.0,step*3.0): continue
		var score:=distance-absf(float(depths[i]-target_steps))*step*1.65
		if score>best:
			best=score
			relay=i
	if settings.get("anchors",{}).has("relay"):
		var terminal:=attachment(settings.anchors.relay,positions,"Relay")
		if terminal.is_empty(): return {}
		relay=terminal.neighbor
		if depths[relay]<int(settings.battery_count)+1:
			error="Move the relay farther from the start to make room for the battery route."
			return {}
	if relay<0:
		error="Not enough connected dry walking space for a horror mission. Free Play remains available."
		return {}
	var route:=PackedInt32Array()
	var cursor:=relay
	while cursor>=0:
		route.insert(0,cursor)
		cursor=parents[cursor]
	var batteries:=PackedInt32Array()
	var fractions: Array=[.47] if settings.battery_count==1 else ([.23,.72] if settings.battery_count==2 else [.23,.47,.72])
	for fraction in fractions:
		var idx:=route[clampi(roundi(float(route.size()-1)*fraction),1,route.size()-2)]
		if not batteries.has(idx): batteries.append(idx)
	# Spawn the threat away from the player, preferably beyond the relay.
	var enemy:=relay
	var enemy_score:=-INF
	for i in positions.size():
		var ds:=positions[i].distance_to(origin)
		var dr:=positions[i].distance_to(positions[relay])
		if ds<maxf(5.0,step*3.0) or dr<step: continue
		var score:=ds*.4-absf(dr-12.0)
		if score>enemy_score:
			enemy_score=score
			enemy=i
	var result:={"positions":positions,"edges":edges,"route":route,"relay":relay,"enemy":enemy,"batteries":batteries,"rules":settings,"navigation":navigation_config()}

	# Place optional stations near their respective legs of the route.
	# Each candidate is part of the same walkable graph as the relay.
	var stops:Array[String]=[]
	if settings.get("require_fuse",false): stops.append("cabinet")
	if settings.get("link_antenna",false): stops.append("antenna")
	if settings.get("antenna_first",false): stops.reverse()
	var stations:=PackedVector3Array()
	for stop in stops:
		var fraction:=.5 if stops.size()==1 else (.33 if stations.is_empty() else .67)
		var center:Vector3=positions[route[roundi((route.size()-1)*fraction)]]
		var best_index:=-1
		var best_cost:=INF
		for i in positions.size():
			var p:=positions[i]
			if i==enemy or p.distance_to(origin)<2.6 or p.distance_to(positions[relay])<2.6: continue
			if depths[i]>depths[relay]+2: continue
			if not stations.is_empty() and p.distance_to(stations[0])<5.0: continue
			var clear:=true
			for b in batteries:
				if p.distance_to(positions[b])<1.4:
					clear=false
					break
			if not clear: continue
			var cost:=absf(p.distance_to(center)-3.5)+absf(depths[i]-depths[relay]*fraction)*step*.35
			if route.has(i): cost+=3.0
			if cost<best_cost:
				best_cost=cost
				best_index=i
		if best_index<0:
			var option:="Find fuse" if stop=="cabinet" else "Link antenna"
			error="Not enough dry ground. Turn off "+option+" in Game Modes or use a larger area."
			return {}
		result[stop]=best_index
		stations.append(positions[best_index])
	return result if place_anchors("horror",result) else {}

# Preserve the exact clicked location. Attach it by a checked edge to a
# nearby reachable grid vertex, never across a bank or a wall.
func attachment(uv:Array,grid:PackedVector3Array,title:String)->Dictionary:
	var at:=Rules.Anchors.offset(uv,size)
	var p:=point(at)
	if not p.is_finite():
		error=title+" needs dry, unobstructed ground inside the map."
		return {}
	var best:=step*1.6
	var neighbor:=-1
	for i in grid.size():
		var d:=at.distance_to(Vector2(grid[i].x,grid[i].z))
		if d<best and (d<.001 or connected(grid[i],p)):
			best=d
			neighbor=i
	if neighbor<0:
		error=title+" needs a dry route. Pick a spot near the dots or move the player start."
		return {}
	return {"point":p,"neighbor":neighbor,"same":best<.001}

func conflict(p:Vector3,item:Dictionary,used:Array,manual_only:bool=false)->String:
	for other in used:
		if manual_only and not other.fixed: continue
		var min_dist:=Rules.Anchors.clearance(item.group,other.group)
		if Vector2(p.x-other.p.x,p.z-other.p.z).length()<min_dist:
			return "%s needs %.1f m clearance from %s." % [item.title,min_dist,other.title]
	return ""

func finalize_mission(mode:String,data:Dictionary)->bool:
	error=Rules.Steps.compile_steps(mode,data)
	if not error.is_empty(): return false
	var devices:=preload("res://scripts/object_placement.gd").resolve(mode,data,self,data.rules.get("events",[]))
	if devices.has("error"):
		error=devices.error
		return false
	if not devices.is_empty(): data.devices=devices
	return true

func place_anchors(mode:String,data:Dictionary)->bool:
	# Common finalization for the five modes. Keep normalized rule centers in
	# saves, and carry the exact current terrain span into standalone missions.
	for rule in data.rules.get("events",[]):
		if rule.trigger in Rules.Events.ZONES:
			data.zone_extent=size
			break
	var pins:Dictionary=data.rules.get("anchors",{})
	if pins.is_empty():
		return finalize_mission(mode,data)
	var slots:=Rules.Anchors.slots(mode,data.rules,data)
	var grid:PackedVector3Array=data.positions
	data.positions=grid.duplicate()
	data.edges=data.edges.duplicate()
	var used:Array=[{"group":"start","title":"Player start","p":grid[0],"fixed":false}]
	for id in pins:
		if id=="start": continue
		if not slots.has(id):
			error="This terrain has fewer slots. Reset anchors or move the start."
			return false
		var item:Dictionary=slots[id]
		var terminal:=attachment(pins[id],grid,item.title)
		if terminal.is_empty(): return false
		error=conflict(terminal.point,item,used)
		if not error.is_empty(): return false
		var index:int=terminal.neighbor
		if not terminal.same:
			index=data.positions.size()
			data.positions.append(terminal.point)
			data.edges.append(terminal.neighbor)
			data.edges.append(index)
		Rules.Anchors.assign(data,item,index)
		if id=="relay" and data.route[-1]!=index: data.route.append(index)
		if item.group=="sites": data.names[item.slot]="Survey station "+str(item.slot+1)
		used.append({"group":item.group,"title":item.title,"p":terminal.point,"fixed":true})
	if data.has("navigation") and grid.size()!=data.positions.size():
		data.navigation.grid_count=grid.size()
	# Reserve all unaffected automatic slots first. Only move automatic
	# placements that would overlap a pin, with a deterministic nearest fit.
	var displaced:Array=[]
	for id in slots:
		if id in ["start","extraction"] or pins.has(id): continue
		var item:Dictionary=slots[id]
		var p:=grid[item.index]
		if not conflict(p,item,used,true).is_empty(): displaced.append(item)
		else: used.append({"group":item.group,"title":item.title,"p":p,"fixed":false})
	for item in displaced:
		var best:=INF
		var chosen:=-1
		for i in range(1,grid.size()):
			var d:=grid[item.index].distance_squared_to(grid[i])
			if d<best and conflict(grid[i],item,used).is_empty():
				best=d
				chosen=i
		if chosen<0:
			error="Leave more space for "+item.title+" or reset the anchors."
			return false
		Rules.Anchors.assign(data,item,chosen)
		used.append({"group":item.group,"title":item.title,"p":grid[chosen],"fixed":false})
	return finalize_mission(mode,data)
