extends RefCounted
## World-local audio mixes and reusable snapshot presets; independent of rules.
const FILE:="user://audio-studio.cfg"
const VERSION:=4
const EVENT_DEFAULTS:={"events":0,"enemies":0}
const FOOTSTEP_DEFAULTS:={"footsteps":0}
const WATER_DEFAULTS:={"water_spatial":false,"water_range":30}
const WATER_MIN:=8
const WATER_MAX:=80
const WORLD_LIMIT:=32
const PRESET_LIMIT:=16
const LAYERS:=["wind","woodland","water","rain","night","unease"]
const LABELS:=["Wind","Woodland birds","Flowing water","Rain","Night insects","Uneasy forest"]
const MODES:=["world","horror","action","survival","exploration","ridge"]
const TITLES:=["World / Free Play","Survival Horror","Action FPS","Survival","Exploration","Signal Ridge"]
const BASE:={"master":80,"wind":0,"woodland":0,"water":0,"rain":0,"night":0,"unease":0}
const PRESETS:={
	"Footsteps only":{"footsteps":60},
	"Quiet outdoors":{"wind":50},
	"Woodland":{"wind":32,"woodland":68},
	"Riverside":{"wind":25,"woodland":24,"water":78},
	"Spatial riverside":{"wind":25,"woodland":24,"water":78,"water_spatial":true},
	"Rainy day":{"wind":25,"rain":82},
	"Quiet night":{"wind":18,"night":76},
	"Uneasy forest":{"wind":30,"night":28,"unease":85},
	"Silence":{}
}
var path:=FILE

static func preset(name:String) -> Dictionary:
	var result:=BASE.merged(WATER_DEFAULTS,true).merged(FOOTSTEP_DEFAULTS,true).merged(EVENT_DEFAULTS,true).merged(PRESETS.get(name,{}),true)
	if name in PRESETS and name not in ["Silence","Footsteps only"]:
		result.footsteps=60
		result.events=60
		result.enemies=50
	return result

# A separate mix keeps existing user presets with this name selectable.
static func encounter_mix()->Dictionary:
	var mix:=preset("Footsteps only")
	mix.footsteps=46
	mix.wind=14
	mix.events=55
	mix.enemies=75
	return mix

static func validated(raw:Variant) -> Dictionary:
	var result:=BASE.merged(WATER_DEFAULTS,true).merged(FOOTSTEP_DEFAULTS,true).merged(EVENT_DEFAULTS,true)
	if not raw is Dictionary: return result
	for key in BASE:
		var v:Variant=raw.get(key,result[key])
		if (v is int or v is float) and is_finite(float(v)) and float(v)>=0 and float(v)<=100 and floorf(float(v))==float(v):
			result[key]=int(v)
	var footsteps:Variant=raw.get("footsteps")
	if (footsteps is int or footsteps is float) and is_finite(float(footsteps)) and footsteps>=0 and footsteps<=100 and floorf(float(footsteps))==float(footsteps): result.footsteps=int(footsteps)
	for key in EVENT_DEFAULTS:
		var value:Variant=raw.get(key)
		if (value is int or value is float) and is_finite(float(value)) and value>=0 and value<=100 and floorf(float(value))==float(value): result[key]=int(value)
	if raw.get("water_spatial") is bool: result.water_spatial=raw.water_spatial
	var distance:Variant=raw.get("water_range")
	if (distance is int or distance is float) and is_finite(float(distance)) and distance>=WATER_MIN and distance<=WATER_MAX and floorf(float(distance))==float(distance): result.water_range=int(distance)
	return result

static func defaults() -> Dictionary:
	return {"world":preset("Silence"),"modes":{}}

# A fresh GLB world has audible footsteps; schema fallback and legacy
# migrations remain silent so saved configurations never gain new sounds.
static func starter() -> Dictionary:
	return {"world":preset("Footsteps only"),"modes":{}}

static func validated_config(raw:Variant) -> Dictionary:
	var result:=defaults()
	if not raw is Dictionary: return result
	result.world=validated(raw.get("world",{}))
	var overrides:Variant=raw.get("modes",{})
	if overrides is Dictionary:
		for mode in MODES.slice(1):
			var item:Variant=overrides.get(mode,null)
			if item is Dictionary and validated(item)==item:
				result.modes[mode]=item.duplicate(true)
	return result

# Upgrade exact v1/v2/v3 legacy overrides, retaining every authored value.
static func migrate(raw:Variant,version:int=1) -> Dictionary:
	if not raw is Dictionary: return defaults()
	var result:=defaults()
	result.world=validated(raw.get("world",{}))
	var overrides:Variant=raw.get("modes",{})
	if overrides is Dictionary:
		for mode in MODES.slice(1):
			var item:Variant=overrides.get(mode)
			if not item is Dictionary: continue
			var upgraded:=validated(item)
			var legacy:=upgraded.duplicate()
			legacy.erase("events")
			legacy.erase("enemies")
			if version<=2: legacy.erase("footsteps")
			if version==1:
				legacy.erase("water_spatial")
				legacy.erase("water_range")
			if legacy==item: result.modes[mode]=upgraded
	return result

static func effective(config:Dictionary,mode:String) -> Dictionary:
	return config.get("modes",{}).get(mode,config.world).duplicate(true)

static func valid_name(name:String) -> bool:
	return name.length()>0 and name.length()<=40 and name==name.strip_edges() and name.is_valid_filename() and not name.contains("\n") and not name.contains("\r") and name not in PRESETS

func config() -> ConfigFile:
	var file:=ConfigFile.new()
	file.load(path)
	return file

func read_world(key:String, use_starter:=true) -> Dictionary:
	if key.is_empty(): return defaults()
	var file:=config()
	var version:Variant=file.get_value("world_"+key,"version",0)
	var mixes:Variant=file.get_value("world_"+key,"mixes",{})
	if version in [1,2,3]: return migrate(mixes,int(version))
	if version!=VERSION: return starter() if use_starter and not file.has_section("world_"+key) else defaults()
	return validated_config(mixes)

func read_sound_manifest(key:String) -> Dictionary:
	if key.is_empty(): return {}
	var value:Variant=config().get_value("world_"+key,"sounds",{})
	return value if value is Dictionary else {}

func write_world(key:String,mixes:Dictionary,sounds:Variant=null) -> bool:
	if key.is_empty() or validated_config(mixes)!=mixes: return false
	var file:=config()
	var section:="world_"+key
	var manifest:Variant=file.get_value(section,"sounds",{}) if sounds==null else sounds
	if not manifest is Dictionary: return false
	if file.has_section(section): file.erase_section(section)
	var worlds:Array[String]=[]
	for name in file.get_sections():
		if name.begins_with("world_"): worlds.append(name)
	while worlds.size()>=WORLD_LIMIT: file.erase_section(worlds.pop_front())
	file.set_value(section,"version",VERSION)
	file.set_value(section,"mixes",mixes)
	if not manifest.is_empty(): file.set_value(section,"sounds",manifest)
	var temp:=path+".tmp"
	if file.save(temp)!=OK: return false
	if DirAccess.rename_absolute(temp,path)!=OK:
		DirAccess.remove_absolute(temp)
		return false
	return true

func read_presets() -> Dictionary:
	var file:=config()
	var result:={}
	if file.get_value("presets","version",0) not in [1,2,3,VERSION]: return result
	var items:Variant=file.get_value("presets","items",{})
	if not items is Dictionary: return result
	for name in items:
		if result.size()>=PRESET_LIMIT: break
		if name is String and valid_name(name) and items[name] is Dictionary:
			result[name]=validated(items[name])
	return result

func write_preset(name:String,mix:Dictionary) -> bool:
	if not valid_name(name) or validated(mix)!=mix: return false
	var items:=read_presets()
	if not items.has(name) and items.size()>=PRESET_LIMIT: return false
	items[name]=mix.duplicate(true)
	var file:=config()
	file.set_value("presets","version",VERSION)
	file.set_value("presets","items",items)
	return file.save(path)==OK

func delete_preset(name:String) -> bool:
	var items:=read_presets()
	if not items.has(name): return false
	items.erase(name)
	var file:=config()
	file.set_value("presets","version",VERSION)
	file.set_value("presets","items",items)
	return file.save(path)==OK
