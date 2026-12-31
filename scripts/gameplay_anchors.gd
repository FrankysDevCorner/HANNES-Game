extends RefCounted
## Stable IDs identify slots within one mode. Coordinates are terrain UVs,
## independent of the current terrain scale, chunk count and window size.
const GROUPS={
	"ridge":{"extraction":"Shuttle pickup","uplinks":"Uplink","veins":"Crystal vein","drones":"Drone"},
	"horror":{"enemy":"Threat","relay":"Relay","cabinet":"Fuse cabinet","antenna":"Antenna","extraction":"Extraction","batteries":"Battery"},
	"action":{"enemies":"Zombie","ammo":"Ammo","health":"Medkit"},
	"survival":{"camp":"Camp","wood":"Wood","food":"Food","water":"Water"},
	"exploration":{"sites":"Survey station"}
}

static func counts(mode:String,r:Dictionary)->Dictionary:
	match mode:
		"ridge": return {"extraction":int(r.has("rescue_seconds")),"uplinks":r.uplink_count,"veins":r.uplink_count+1,"drones":r.drone_count}
		"horror": return {"enemy":1,"relay":1,"cabinet":int(r.get("require_fuse",false)),"antenna":int(r.get("link_antenna",false)),"extraction":int(not r.get("finish_at_relay",false)),"batteries":r.battery_count}
		"action": return {"enemies":r.enemy_limit,"ammo":2,"health":2}
		"survival": return {"camp":1,"wood":r.wood_required,"food":maxi(4,ceili((float(r.duration)*float(r.food_drain)-70.0)/35.0)+1),"water":maxi(4,ceili((float(r.duration)*float(r.water_drain)-65.0)/40.0)+1)}
		"exploration": return {"sites":r.station_count}
	return {}

static func slots(mode:String,r:Dictionary,mission:Dictionary={})->Dictionary:
	var out:={"start":{"title":"Player start","index":0,"group":"start","slot":-1}}
	var limits:=counts(mode,r)
	for key in limits:
		var multiple:bool=key in ["uplinks","veins","drones","enemies","ammo","health","wood","food","water","sites","batteries"]
		var n:int=limits[key]
		if multiple and not mission.is_empty(): n=mission[key].size()
		for i in n:
			var id:String=key+("_"+str(i+1) if multiple else "")
			var label:String=GROUPS[mode][key]+(" "+str(i+1) if multiple else "")
			var idx:=0
			if not mission.is_empty(): idx=mission[key][i] if multiple else mission.get(key,0)
			out[id]={"title":label,"index":idx,"group":key,"slot":i if multiple else -1}
	return out

static func validated(mode:String,r:Dictionary,raw:Variant)->Dictionary:
	var out:={}
	if not raw is Dictionary or raw.is_empty() or not GROUPS.has(mode): return out
	for id in slots(mode,r):
		var uv:Variant=raw.get(id)
		if not uv is Array or uv.size()!=2: continue
		var valid:=true
		for v in uv:
			if not (v is float or v is int) or not is_finite(v) or v<0 or v>1: valid=false
		if valid: out[id]=[float(uv[0]),float(uv[1])]
	return out

static func offset(uv:Array,extent:Vector2)->Vector2:
	return (Vector2(uv[0],uv[1])-Vector2(.5,.5))*extent

static func assign(data:Dictionary,item:Dictionary,index:int)->void:
	if item.slot<0: data[item.group]=index
	else: data[item.group][item.slot]=index
	item.index=index

static func clearance(a:String,b:String)->float:
	var enemies:=["enemy","enemies","drones"]
	var objectives:=["uplinks","veins","relay","cabinet","antenna","extraction","sites","camp"]
	if a in enemies or b in enemies:
		if a=="start" or b=="start": return 5.0
		if a in enemies and b in enemies: return 2.6
	if (a in objectives or a=="start") and (b in objectives or b=="start"): return 2.6
	return 1.6
