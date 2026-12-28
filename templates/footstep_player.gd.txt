extends AudioStreamPlayer
## First-person one-shot player. No per-frame processing or timer of its own.
## Surface selection runs only when actual grounded travel reaches a stride.
const SURFACES:=["grass","gravel","wood","hard"]
const WALK_STRIDE:=1.65
const SPRINT_STRIDE:=2.20
@export var clips:Dictionary={}
var accumulated:=0.0
var last_indices:Dictionary={}
var steps_emitted:=0
var last_surface:=""

func reset_stride(stop_sound:bool=false) -> void:
	accumulated=0.0
	if stop_sound: stop()

func advance(walker:CharacterBody3D,distance:float,grounded:bool,intent:bool,sprinting:bool) -> void:
	if not grounded or not intent or not is_finite(distance) or distance<.002 or distance>2.0:
		reset_stride()
		return
	accumulated+=distance
	var stride:=SPRINT_STRIDE if sprinting else WALK_STRIDE
	if accumulated<stride: return
	# Never emit a catch-up burst, even after a slow frame or reset.
	accumulated=fmod(accumulated,stride)
	var surface:=floor_surface(walker)
	play_surface(surface,sprinting)

func play_surface(surface:String,sprinting:bool=false) -> void:
	var options:Variant=clips.get(surface,clips.get("grass",[]))
	if not options is Array or options.is_empty(): return
	var previous:int=last_indices.get(surface,-1)
	var index:=randi_range(0,options.size()-1)
	if options.size()>1 and index==previous: index=(index+1+randi_range(0,options.size()-2))%options.size()
	last_indices[surface]=index
	stream=options[index]
	pitch_scale=randf_range(.94,1.06)*(1.03 if sprinting else 1.0)
	last_surface=surface
	steps_emitted+=1
	if is_inside_tree(): play()

# Use the actual slide contact first; a single short downward ray is used
# only at a footfall when the floor snap did not expose a contact.
func floor_surface(walker:CharacterBody3D) -> String:
	if not walker.global_position.is_finite(): return "grass"
	var world:=walker.get_parent() as Node3D
	if world==null: return "grass"
	var best:=cos(walker.floor_max_angle)
	var collider:Node=null
	var point:=walker.global_position
	for i in walker.get_slide_collision_count():
		var hit:=walker.get_slide_collision(i)
		var normal:=hit.get_normal().dot(walker.up_direction)
		if normal>=best and hit.get_collider() is Node:
			best=normal
			collider=hit.get_collider()
			point=hit.get_position()
	if collider==null and walker.is_inside_tree():
		var query:=PhysicsRayQueryParameters3D.create(walker.global_position+Vector3.UP*.1,walker.global_position-Vector3.UP*1.35,walker.collision_mask,[walker.get_rid()])
		var hit:=walker.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.get("collider") is Node and hit.normal.dot(walker.up_direction)>=cos(walker.floor_max_angle):
			collider=hit.collider
			point=hit.position
	return classify(world,collider,world.to_local(point))

static func classify(world:Node3D,collider:Node,local_contact:Vector3) -> String:
	var node:=collider
	var bridge_type:=""
	var group:=""
	while is_instance_valid(node) and node!=world:
		var override:Variant=node.get_meta("footstep_surface","")
		if override is String and override in SURFACES: return override
		if node.has_meta("bridge_type"): bridge_type=str(node.get_meta("bridge_type"))
		if node.get_parent()==world: group=str(node.name)
		node=node.get_parent()
	if group=="Bridges": return "wood" if bridge_type=="timber" else "hard"
	if group in ["Buildings","Assets"]: return "hard"
	# Only terrain falls back to semantic authored road metadata, never a deck.
	if group=="Terrain" or collider==null:
		var roads:PackedVector3Array=world.get_meta("footstep_roads",PackedVector3Array())
		if road_at(Vector2(local_contact.x,local_contact.z),roads): return "gravel"
		return "grass"
	return "hard"

static func road_at(point:Vector2,segments:PackedVector3Array) -> bool:
	# Paired Vector3: X,Z path position in x,z; radius in y of the first.
	# Cheap bounding-box rejection before exact distance; max 8192 segments
	# from validated Studio road metadata, evaluated per footfall only.
	for i in range(0,segments.size()-1,2):
		var a:=segments[i]
		var b:=segments[i+1]
		var radius:=a.y
		if point.x<minf(a.x,b.x)-radius or point.x>maxf(a.x,b.x)+radius or point.y<minf(a.z,b.z)-radius or point.y>maxf(a.z,b.z)+radius: continue
		var closest:=Geometry2D.get_closest_point_to_segment(point,Vector2(a.x,a.z),Vector2(b.x,b.z))
		if point.distance_squared_to(closest)<=radius*radius: return true
	return false
