extends RefCounted
## Editor and planner share a finite catalog. Only tokens travel in a saved
## world. The packed mission gets a copy resolved against its actual layout.
const Anchors=preload("res://scripts/gameplay_anchors.gd")
const LIMIT:=12
const ACTIONS={
	"power":"Power an uplink",
	"reach":"Reach a location","hold":"Hold a location","kill":"Eliminate a zombie",
	"clear":"Clear the area","record":"Record a station","collect":"Collect a supply",
	"fire":"Light the signal fire","rescue":"Wait for rescue","cabinet":"Take the fuse",
	"antenna":"Link the antenna","relay":"Activate the relay","extract":"Escape"}
const DURATIONS:=[5,10,15,20,30]
const AT={"fire":"camp","cabinet":"cabinet","antenna":"antenna","relay":"relay","extract":"extraction"}

static func original(mode:String,r:Dictionary)->Array:
	match mode:
		"horror":
			var order:Array=[]
			if r.get("require_fuse",false): order.append("cabinet")
			if r.get("link_antenna",false): order.append("antenna")
			if r.get("antenna_first",false): order.reverse()
			order.append("relay")
			if not r.get("finish_at_relay",false): order.append("extract")
			return order
		"ridge":
			var order:Array=[]
			for i in int(r.uplink_count): order.append("power:uplinks_"+str(i+1))
			return order
		"action": return ["clear"]
		"survival": return ["fire","rescue"]
		"exploration":
			var order:Array=[]
			for i in int(r.station_count): order.append("record:sites_"+str(i+1))
			return order
	return []

static func example(mode:String,r:Dictionary)->Array:
	var order:=original(mode,r)
	match mode:
		"ridge":
			order.push_front("reach:veins_1")
			if not r.has("rescue_seconds"): order.append("hold:start:10")
		"action": return ["reach:ammo_1","hold:ammo_1:10","clear","reach:start"]
		"horror":
			order.push_front("reach:batteries_1")
			order.insert(order.find("relay"),"hold:relay:5")
		"survival": return ["collect:water_1","fire","hold:camp:10","rescue"]
		"exploration":
			order.reverse()
			order.append("reach:start")
	return order

static func catalog(mode:String,r:Dictionary,mission:Dictionary={})->Dictionary:
	var out:={}
	var slots:=Anchors.slots(mode,r,mission)
	for id in slots:
		var s:Dictionary=slots[id]
		if mode=="ridge" and s.group=="extraction": continue
		if s.group in ["enemy","enemies","drones"]:
			if mode=="action": add(out,"kill",id,s,"Eliminate "+s.title.to_lower())
			continue
		var place:String=s.title.to_lower()
		if s.group=="ammo": place=place.replace("ammo","ammo cache")
		if s.group=="start": place="start"
		add(out,"reach",id,s,"Return to start" if id=="start" else "Reach "+place)
		for seconds in DURATIONS: add(out,"hold",id,s,"Hold at "+place+" for %d s"%seconds,seconds)
		if s.group=="uplinks": add(out,"power",id,s,"Power uplink "+str(s.slot+1))
		if s.group=="sites": add(out,"record",id,s,"Record station "+str(s.slot+1))
		if s.group in ["food","wood","water"]: add(out,"collect",id,s,"Collect "+place)
	for kind in original(mode,r):
		if kind.begins_with("record:") or kind.begins_with("power:"): continue
		var id:String=AT.get(kind,"")
		var title:String=ACTIONS[kind]
		if kind=="relay" and r.get("hold_seconds",0)>0: title+=" (%d s)"%r.hold_seconds
		if kind=="rescue": title+=" (%d s)"%r.duration
		add(out,kind,"",slots.get(id,{}),title)
	return out

static func add(out:Dictionary,kind:String,id:String,s:Dictionary,title:String,seconds:=0)->void:
	var token:=kind+(":"+id if not id.is_empty() else "")+(":"+str(seconds) if seconds else "")
	out[token]={"kind":kind,"name":title,"target":id,"label":s.get("title",""),"index":s.get("index",-1),"slot":s.get("slot",-1),"seconds":seconds}

static func problem(mode:String,r:Dictionary,sequence:Variant,options:Dictionary)->String:
	if not sequence is Array or sequence.is_empty() or sequence.size()>LIMIT: return "Choose between 1 and 12 steps."
	var done:={}
	var route:Array=[]
	var last:=""
	for token in sequence:
		if not token is String or not options.has(token): return "A mission step needs a missing slot. Edit the mission or restore that slot."
		var kind:String=options[token].kind
		if token==last: return "Remove the repeated step or put another step between them."
		if kind not in ["reach","hold"] and done.has(token): return "Use each one-time action only once."
		if kind=="kill" and done.has("clear"): return "Eliminate a specific zombie before clearing the area."
		if kind in ["cabinet","antenna","relay","extract"]: route.append(token)
		done[token]=true
		last=token
	if mode=="ridge":
		for token in original(mode,r):
			if not done.has(token): return "Include each uplink once. You can change their order."
	if mode=="horror":
		if route!=original(mode,r): return "Keep the Horror goals in their Game Modes order. Insert locations between them."
		if sequence.back()!=route.back(): return "Finish with "+options[route.back()].name+"."
	return ""

static func compile_steps(mode:String,mission:Dictionary)->String:
	var r:Dictionary=mission.rules
	if not r.has("sequence"): return ""
	var choices:=catalog(mode,r,mission)
	var message:=problem(mode,r,r.sequence,choices)
	if not message.is_empty(): return message
	var steps:Array=[]
	for token in r.sequence: steps.append(choices[token].duplicate())
	mission.objectives=steps
	return ""
