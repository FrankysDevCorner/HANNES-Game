extends RefCounted
## Editor and mission planning share the same ground and clearance checks.
const Slots=preload("res://scripts/gameplay_anchors.gd")
const Events=preload("res://scripts/world_events.gd")
const HALF_GATE:=1.85

static func xz(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)

static func uv(at:Vector2,extent:Vector2)->Array:
	var p:=at/extent+Vector2(.5,.5)
	return [p.x,p.y]

static func reservations(mode:String,mission:Dictionary)->Array:
	var used:=[]
	for item in Slots.slots(mode,mission.rules,mission).values():
		var p:Vector3=mission.positions[item.index]
		used.append([xz(p),1.35 if item.group=="start" else 1.0])
	return used

static func spot(ground:RefCounted,mission:Dictionary,used:Array,coords:Array,kind:String,angle:int)->Vector3:
	var at:=Slots.offset(coords,ground.size)
	var radius:=HALF_GATE if kind=="gate" else (.75 if kind=="generator" else .45)
	for item in used:
		if at.distance_to(item[0])<radius+item[1]: return Vector3.INF
	var hit:Dictionary=ground.attachment(coords,mission.positions,kind.capitalize())
	if hit.is_empty(): return Vector3.INF
	var p:Vector3=hit.point
	# Check the width of the gate and the feet of each device.
	var axis:=Vector2.RIGHT.rotated(-deg_to_rad(angle))
	for fraction in ([-1.0,-.67,-.33,.33,.67,1.0] if kind=="gate" else [-.7,.7]):
		var sample:Vector3=ground.point(at+axis*radius*fraction)
		if not sample.is_finite() or absf(sample.y-p.y)>.30: return Vector3.INF
	used.append([at,radius])
	return p

static func resolve(mode:String,mission:Dictionary,ground:RefCounted,events:Array)->Dictionary:
	var out:={}
	var used:=[]
	for i in events.size():
		var rule:Dictionary=events[i]
		if rule.trigger not in Events.DEVICES: continue
		if mission.is_empty(): return {"error":"Choose a playable terrain before placing objects."}
		if used.is_empty(): used=reservations(mode,mission)
		var pair:={}
		for key in ["source","target"]:
			var kind:String=rule.trigger if key=="source" else rule.effect
			var pos:=spot(ground,mission,used,rule[key],kind,rule.angle)
			if not pos.is_finite():
				return {"error":"Event %02d   ·   Move the %s to clear, level ground near the start."%[i+1,kind]}
			pair[key]=pos
		out[i]=pair
	return out

static func suggest(mode:String,mission:Dictionary,ground:RefCounted,events:Array,device:String,effect:String)->Dictionary:
	if mission.is_empty(): return {}
	var used:=reservations(mode,mission)
	for event in events:
		if event.trigger not in Events.DEVICES: continue
		used.append([Slots.offset(event.source,ground.size),.8])
		used.append([Slots.offset(event.target,ground.size),HALF_GATE if event.effect=="gate" else .5])
	var start:=xz(mission.positions[0])
	var direction:Vector2=-xz(ground.world.get_node("Player").home.basis.z).normalized()
	if mode=="ridge": direction=(xz(mission.positions[mission.veins[0]])-start).normalized()
	var side:=direction.orthogonal()
	var angle:=posmod(roundi(-side.angle()/PI*4),8)*45
	var result:=Events.make_device(device,effect,[],[],angle)
	for key in ["source","target"]:
		var goal:=start+direction*(3.25 if key=="source" else 7.0)+side*(1.15 if key=="source" else -.45)
		var kind:=device if key=="source" else effect
		var candidates:Array[Vector2]=[goal]
		var ranked:Array[Vector2]=[]
		for p in mission.positions:
			ranked.append(xz(p))
		ranked.sort_custom(func(a:Vector2,b:Vector2): return a.distance_squared_to(goal)<b.distance_squared_to(goal))
		candidates.append_array(ranked.slice(0,100))
		for p in candidates:
			var coords:=uv(p,ground.size)
			if not Events.valid_center(coords): continue
			if not spot(ground,mission,used,coords,kind,angle).is_finite(): continue
			result[key]=coords
			break
		if result[key].is_empty(): return {}
	return result
