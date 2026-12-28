extends RefCounted
## Pure, bounded local world and reusable atmosphere preferences.
const FILE:="user://environment-studio.cfg"
const VERSION:=1
const WORLD_LIMIT:=32
const PRESET_LIMIT:=16
const SKIES:=["clear","cloudy","golden","overcast","night","alien"]
const SKY_LABELS:=["Clear (procedural)","Cloudy Day","Golden Hour","Overcast","Horror Night","Alien World"]
const BUILTINS:=["Original daylight","Cloudy Day","Golden Hour","Overcast","Horror Night","Alien World"]
const BASE:={
	"sky":"clear","sky_energy":1.0,"sky_rotation":0.0,
	"sky_top":Color("#527f9a"),"sky_horizon":Color("#c2d6d9"),
	"sun_elevation":48.0,"sun_azimuth":-35.0,"sun_color":Color.WHITE,
	"sun_energy":1.1,"shadows":true,"ambient_color":Color("#c2d7e5"),"ambient_energy":.65,
	"fog_enabled":false,"fog_color":Color("#a8bdce"),"fog_density":.006,"fog_sky_affect":.25
}
const RANGE:={
	"sky_energy":[.1,2.0,.05],"sky_rotation":[-180.0,180.0,1.0],
	"sun_elevation":[-10.0,90.0,1.0],"sun_azimuth":[-180.0,180.0,1.0],
	"sun_energy":[0.0,2.5,.05],"ambient_energy":[0.0,1.5,.05],
	"fog_density":[0.0,.08,.001],"fog_sky_affect":[0.0,1.0,.05]
}
const PRESETS:={
	"Original daylight":{},
	"Cloudy Day":{"sky":"cloudy","fog_enabled":true,"fog_density":.002,"fog_color":Color("#bdd0da")},
	"Golden Hour":{"sky":"golden","sun_elevation":12.0,"sun_azimuth":-75.0,"sun_color":Color("#ffc087"),"sun_energy":1.35,"ambient_color":Color("#c2a8b7"),"ambient_energy":.48,"fog_enabled":true,"fog_color":Color("#e2b495"),"fog_density":.006,"fog_sky_affect":.15},
	"Overcast":{"sky":"overcast","sun_elevation":54.0,"sun_color":Color("#dce4ef"),"sun_energy":.28,"shadows":false,"ambient_color":Color("#b7c4d2"),"ambient_energy":.78,"fog_enabled":true,"fog_color":Color("#b5c3cb"),"fog_density":.012,"fog_sky_affect":.35},
	"Horror Night":{"sky":"night","sun_elevation":38.0,"sun_azimuth":43.0,"sun_color":Color("#91aada"),"sun_energy":.08,"shadows":false,"ambient_color":Color("#7f94c0"),"ambient_energy":.09,"fog_enabled":true,"fog_color":Color("#202e43"),"fog_density":.018,"fog_sky_affect":.25,"sky_energy":.75},
	"Alien World":{"sky":"alien","sun_elevation":19.0,"sun_azimuth":-55.0,"sun_color":Color("#efb1d5"),"sun_energy":.8,"ambient_color":Color("#9c8acb"),"ambient_energy":.55,"fog_enabled":true,"fog_color":Color("#8d749f"),"fog_density":.007,"fog_sky_affect":.12}
}
var path:=FILE

static func preset(name: String) -> Dictionary:
	return BASE.merged(PRESETS.get(name,{}),true)

static func defaults() -> Dictionary:
	return preset("Cloudy Day")

static func valid_color(value: Variant) -> bool:
	if not value is Color: return false
	return is_finite(value.r) and is_finite(value.g) and is_finite(value.b) and is_finite(value.a) and value.r>=0.0 and value.r<=1.0 and value.g>=0.0 and value.g<=1.0 and value.b>=0.0 and value.b<=1.0 and value.a==1.0

static func validated(raw: Variant) -> Dictionary:
	var out:=defaults()
	if not raw is Dictionary: return out
	for k in BASE:
		var value:Variant=raw.get(k,out[k])
		if k=="sky":
			if value is String and value in SKIES: out[k]=value
		elif BASE[k] is Color:
			if valid_color(value): out[k]=value
		elif BASE[k] is bool:
			if value is bool: out[k]=value
		elif value is float or value is int:
			var number:=float(value)
			if is_finite(number) and number>=float(RANGE[k][0]) and number<=float(RANGE[k][1]): out[k]=number
	return out

static func valid_name(name: String) -> bool:
	return name.length()>0 and name.length()<=40 and name==name.strip_edges() and name.is_valid_filename() and not name.contains("\n") and not name.contains("\r") and name not in BUILTINS

func config() -> ConfigFile:
	var file:=ConfigFile.new()
	file.load(path)
	return file

func read_world(key: String) -> Dictionary:
	if key.is_empty(): return defaults()
	var file:=config()
	if file.get_value("world_"+key,"version",0)!=VERSION: return defaults()
	return validated(file.get_value("world_"+key,"profile",{}))

func write_world(key: String,profile: Dictionary) -> bool:
	if key.is_empty() or validated(profile)!=profile: return false
	var file:=config()
	var section:="world_"+key
	if file.has_section(section): file.erase_section(section)
	var worlds:Array[String]=[]
	for name in file.get_sections():
		if name.begins_with("world_"): worlds.append(name)
	while worlds.size()>=WORLD_LIMIT: file.erase_section(worlds.pop_front())
	file.set_value(section,"version",VERSION)
	file.set_value(section,"profile",profile)
	return file.save(path)==OK

func read_presets() -> Dictionary:
	var file:=config()
	var result:={}
	if file.get_value("presets","version",0)!=VERSION: return result
	var items:Variant=file.get_value("presets","items",{})
	if not items is Dictionary: return result
	for key in items:
		if result.size()>=PRESET_LIMIT: break
		if key is String and valid_name(key) and items[key] is Dictionary:
			result[key]=validated(items[key])
	return result

func write_preset(name: String,profile: Dictionary) -> bool:
	if not valid_name(name) or validated(profile)!=profile: return false
	var items:=read_presets()
	if not items.has(name) and items.size()>=PRESET_LIMIT: return false
	items[name]=profile.duplicate(true)
	var file:=config()
	file.set_value("presets","version",VERSION)
	file.set_value("presets","items",items)
	return file.save(path)==OK

func delete_preset(name: String) -> bool:
	var items:=read_presets()
	if not items.has(name): return false
	items.erase(name)
	var file:=config()
	file.set_value("presets","version",VERSION)
	file.set_value("presets","items",items)
	return file.save(path)==OK
