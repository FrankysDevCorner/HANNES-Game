extends RefCounted
## Versioned, bounded Game-owned profiles, separated from terrain and asset
## preferences. The selected mode's normalized values travel in its mission.
const Events=preload("res://scripts/world_events.gd")
const Steps=preload("res://scripts/mission_steps.gd")
const Anchors=preload("res://scripts/gameplay_anchors.gd")
const FILE:="user://game-mode-rules.cfg"
const VERSION:=1
const TRANSMISSION_SECONDS:=[0,10,20,30]
const SHUTTLE_TIMES:=[0,5,10,15,20,30]
const LIMIT:=32
const Profiles=preload("res://scripts/environment_profiles.gd")
const MODE_IDS:=["horror","action","survival","exploration","ridge"]
const TITLES:=["Survival Horror","Action FPS","Survival","Exploration","Signal Ridge"]
const GOALS={
	"ridge":"Mine gold crystals and power the uplinks. Spend a cell on an EMP to disable nearby drones.",
	"horror":"Find the relay, activate it, and escape. Manage your flashlight and avoid the threat.",
	"action":"Clear the zombie encounter. Find supplies, manage your ammunition and stay alive.",
	"survival":"Stay alive until rescue arrives. Gather supplies and light the signal fire.",
	"exploration":"Explore the terrain and record survey stations. Use your map to find your way."
}
const NOTES={
	"ridge":"Hold E to mine. Press E to power an uplink. Q releases an EMP. Depleted crystals grow back.",
	"horror":"Relay distance is approximate and depends on reachable terrain.",
	"action":"Enemy count is a maximum; the terrain determines the actual encounter size.",
	"survival":"Supply placement adapts to duration and drain rates.",
	"exploration":"The map remains available without compass guidance."
}
const FIELDS:={
	"ridge":[
		{"id":"uplink_count","label":"Research stations","default":3,"min":1,"max":5,"step":1,"unit":""},
		{"id":"drone_count","label":"Patrol drones","default":2,"min":0,"max":4,"step":1,"unit":""},
		{"id":"charge_cost","label":"Cells per uplink","default":1,"min":1,"max":3,"step":1,"unit":""},
		{"id":"emp_seconds","label":"EMP duration","default":7,"min":3,"max":15,"step":1,"unit":"s"},
		{"id":"drone_speed","label":"Drone speed","default":2.5,"min":1.0,"max":5.0,"step":0.25,"unit":"m/s"}
	],
	"horror":[
		{"id":"start_charge","label":"Initial flashlight charge","default":25.0,"min":5.0,"max":36.0,"step":1.0,"unit":"s"},
		{"id":"pickup_charge","label":"Charge per battery","default":22.0,"min":5.0,"max":36.0,"step":1.0,"unit":"s"},
		{"id":"battery_count","label":"Battery pickups","default":3,"min":1,"max":3,"step":1,"unit":""},
		{"id":"enemy_speed","label":"Threat movement speed","default":3.7,"min":1.0,"max":6.0,"step":0.1,"unit":"m/s"},
		{"id":"relay_distance","label":"Target relay distance","default":38.0,"min":15.0,"max":50.0,"step":1.0,"unit":"m"}
	],
	"action":[
		{"id":"enemy_limit","label":"Maximum enemies","default":6,"min":1,"max":10,"step":1,"unit":""},
		{"id":"enemy_hits","label":"Hits per enemy","default":2,"min":1,"max":3,"step":1,"unit":""},
		{"id":"enemy_speed","label":"Enemy movement speed","default":2.25,"min":1.0,"max":4.5,"step":0.25,"unit":"m/s"},
		{"id":"player_health","label":"Player health","default":100,"min":50,"max":150,"step":5,"unit":""},
		{"id":"attack_damage","label":"Contact damage","default":12,"min":4,"max":25,"step":1,"unit":""},
		{"id":"start_reserve","label":"Starting reserve ammunition","default":6,"min":0,"max":24,"step":1,"unit":""}
	],
	"survival":[
		{"id":"duration","label":"Rescue countdown","default":120.0,"min":30.0,"max":180.0,"step":15.0,"unit":"s"},
		{"id":"food_drain","label":"Food drain","default":1.0,"min":0.4,"max":1.4,"step":0.05,"unit":"/s"},
		{"id":"water_drain","label":"Water drain","default":1.35,"min":0.5,"max":1.75,"step":0.05,"unit":"/s"},
		{"id":"wood_required","label":"Wood for signal fire","default":3,"min":1,"max":6,"step":1,"unit":""}
	],
	"exploration":[
		{"id":"station_count","label":"Survey stations","default":4,"min":2,"max":6,"step":1,"unit":""},
		{"id":"survey_spread","label":"Search radius multiplier","default":1.0,"min":0.5,"max":1.5,"step":0.1,"unit":"×"},
		{"id":"guidance","label":"Compass guidance","default":true}
	]
}
var path:=FILE

static func mode_defaults(mode: String) -> Dictionary:
	var out:={}
	for field in FIELDS.get(mode,[]):
		out[field.id]=field.default
	return out

static func defaults() -> Dictionary:
	var out:={}
	for mode in MODE_IDS: out[mode]=mode_defaults(mode)
	return out

static func validated_mode(mode: String, raw: Variant) -> Dictionary:
	var out:=mode_defaults(mode)
	if not raw is Dictionary: return out
	for field in FIELDS.get(mode,[]):
		var value: Variant=raw.get(field.id,field.default)
		if field.default is bool:
			if value is bool: out[field.id]=value
			continue
		if not (value is float or value is int): continue
		var number:=float(value)
		if not is_finite(number) or number<float(field.min) or number>float(field.max): continue
		if field.default is int:
			if number==floorf(number): out[field.id]=int(number)
		else:
			out[field.id]=number
	# Optional goals stay sparse so classic worlds retain their original rules.
	if mode=="ridge":
		var wait_time:Variant=raw.get("rescue_seconds",0)
		if (wait_time is int or wait_time is float) and wait_time>0 and wait_time<=30 and wait_time==floorf(wait_time) and int(wait_time) in SHUTTLE_TIMES:
			out.rescue_seconds=int(wait_time)
	if mode=="action" and raw.get("senses") is bool and raw.senses:
		out.senses=true
	if mode=="horror":
		for key in ["require_fuse","link_antenna","finish_at_relay"]:
			if raw.get(key) is bool and raw[key]: out[key]=true
		if out.has("require_fuse") and out.has("link_antenna") and raw.get("antenna_first") is bool and raw.antenna_first:
			out.antenna_first=true
		var seconds:Variant=raw.get("hold_seconds",0)
		if (seconds is int or seconds is float) and seconds>0 and seconds<=30 and seconds==floorf(seconds) and int(seconds) in TRANSMISSION_SECONDS:
			out.hold_seconds=int(seconds)
	var events:=Events.validated(raw.get("events",[]))
	if not events.is_empty(): out.events=events
	var pins:=Anchors.validated(mode,out,raw.get("anchors"))
	if not pins.is_empty(): out.anchors=pins
	if raw.has("sequence") and mode in MODE_IDS and Steps.problem(mode,out,raw.sequence,Steps.catalog(mode,out)).is_empty():
		out.sequence=raw.sequence.duplicate()
	return out

static func validated(raw: Variant) -> Dictionary:
	var out:=defaults()
	if not raw is Dictionary: return out
	for mode in MODE_IDS: out[mode]=validated_mode(mode,raw.get(mode,{}))
	var atmospheres:=validated_atmospheres(raw.get("atmospheres",{}))
	if not atmospheres.is_empty(): out["atmospheres"]=atmospheres
	return out

# Optional mode-level values live in the same transaction as the gameplay rules.
# Missing values retain R32 behaviour; "world" explicitly opts Horror out of its
# legacy dark atmosphere. Presets are copied, not mutable cross-world references.
static func validated_atmospheres(raw: Variant) -> Dictionary:
	var out:={}
	if not raw is Dictionary: return out
	for mode in MODE_IDS:
		var item:Variant=raw.get(mode,null)
		if mode=="horror" and item is String and item=="world": out[mode]="world"
		elif item is Dictionary and Profiles.validated(item)==item:
			out[mode]=item.duplicate(true)
	return out

static func mode_atmosphere(rules:Dictionary,mode:String) -> Variant:
	return rules.get("atmospheres",{}).get(mode,null)

# The stored choice decides the source. Matching colors may still be a
# separate mode snapshot, so comparing the rendered profiles is insufficient.
static func atmosphere_source(rules:Dictionary,mode:String)->String:
	var value:Variant=mode_atmosphere(rules,mode)
	if value is Dictionary: return "Mode only"
	if value==null and mode=="horror": return "Horror default"
	return "World lighting"

static func default_atmosphere(mode:String,world:Dictionary) -> Dictionary:
	if mode!="horror": return world.duplicate(true)
	# Exact appearance of the original automatic Horror lighting for preview.
	var result:=world.duplicate(true)
	result.merge({"sky":"alien" if world.sky=="alien" else "night","sky_energy":.55,"ambient_color":Color("#687a9f"),"ambient_energy":.04,"fog_enabled":true,"fog_color":Color("#101b2c"),"fog_density":.018,"fog_sky_affect":.45,"sun_color":Color("#91aada"),"sun_energy":.045,"shadows":false},true)
	return result

static func effective_atmosphere(rules:Dictionary,mode:String,world:Dictionary) -> Dictionary:
	var value:Variant=mode_atmosphere(rules,mode)
	if value is Dictionary: return value.duplicate(true)
	if value=="world": return world.duplicate(true)
	return default_atmosphere(mode,world)

static func key_for(data: Dictionary) -> String:
	if data.is_empty(): return ""
	var context:=HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	if data.get("glb") is PackedByteArray:
		context.update(data.glb)
	elif data.get("samples") is PackedFloat32Array:
		context.update(data.samples.to_byte_array())
	else: return ""
	# Original source identity, not visual replacements or live progress.
	context.update(JSON.stringify([data.get("name",""),data.get("terrain",{}),data.get("spawn",[]),data.get("spawn_yaw",0),data.get("water_level",null),data.get("rivers",[]),data.get("water_bodies",[]),data.get("buildings",[]),data.get("bridges",[])]).to_utf8_buffer())
	return context.finish().hex_encode()

func read(key: String) -> Dictionary:
	if key.is_empty(): return defaults()
	var config:=ConfigFile.new()
	if config.load(path)!=OK or config.get_value(key,"version",0)!=VERSION: return defaults()
	return validated(config.get_value(key,"rules",{}))

func write(key: String,rules: Dictionary) -> bool:
	if key.is_empty() or validated(rules)!=rules: return false
	var config:=ConfigFile.new()
	config.load(path)
	if config.has_section(key): config.erase_section(key)
	while config.get_sections().size()>=LIMIT:
		config.erase_section(config.get_sections()[0])
	config.set_value(key,"version",VERSION)
	config.set_value(key,"rules",rules)
	return config.save(path)==OK
