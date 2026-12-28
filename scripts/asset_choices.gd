extends RefCounted
## Local Game-owned choices; never written into the Studio project.
const FILE := "user://asset-choices.cfg"
const LIMIT := 32
const WorldScale = preload("res://scripts/world_scale.gd")
const VegetationConfig = preload("res://scripts/vegetation_config.gd")
const RenderConfig = preload("res://scripts/vegetation_render_config.gd")
var path := FILE

static func key_for(data: Dictionary) -> String:
	if not data.has("glb"): return ""
	var anchors: Array = []
	for i in data.get("assets",[]).size():
		var a: Dictionary = data.assets[i]
		if a.get("neutral_anchor",false):
			anchors.append([i,a.center,a.rotation,a.scale])
	# R31: gameplay roles can be themed even in a bare GLB world.
	# Keep the existing hash formula for all previously editable worlds.
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(data.glb)
	hash_context.update(JSON.stringify([data.name,anchors,data.get("vegetation_zones",data.get("vegetation",{}))]).to_utf8_buffer())
	return hash_context.finish().hex_encode()

static func validated(data: Dictionary, choices: Variant, catalog: RefCounted) -> Dictionary:
	var result := {}
	if not choices is Dictionary: return result
	for i in data.get("assets",[]).size():
		if not data.assets[i].get("neutral_anchor",false): continue
		var id: Variant = choices.get(str(i),"crate")
		if id is String and id!="crate" and not catalog.entry(id).is_empty():
			result[str(i)]=id
	return result

func read(key: String, data: Dictionary, catalog: RefCounted) -> Dictionary:
	if key.is_empty(): return {}
	var config := ConfigFile.new()
	if config.load(path)!=OK: return {}
	return validated(data,config.get_value(key,"choices",{}),catalog)

func read_profile(key: String, data: Dictionary) -> String:
	if key.is_empty() or (not data.has("vegetation") and not data.has("vegetation_zones")): return "original"
	var config := ConfigFile.new()
	if config.load(path)!=OK: return "original"
	return "stylized" if config.get_value(key,"profile","original")=="stylized" else "original"

# Transform overrides are Game-owned and keyed by the original neutral anchors.
# Older R17 choices contain no transform field and retain Studio's values.
static func validated_transforms(data: Dictionary, values: Variant) -> Dictionary:
	var result := {}
	if not values is Dictionary: return result
	for i in data.get("assets",[]).size():
		var a: Dictionary = data.assets[i]
		var key := str(i)
		if not a.get("neutral_anchor",false) or not values.has(key): continue
		var value: Variant = values[key]
		if not value is Dictionary or value.size()!=2: continue
		var rotation: Variant = value.get("rotation")
		var scale: Variant = value.get("scale")
		if not (rotation is float or rotation is int) or not (scale is float or scale is int): continue
		if not is_finite(float(rotation)) or not is_finite(float(scale)) or float(rotation)<-180 or float(rotation)>180 or float(scale)<.25 or float(scale)>4: continue
		result[key]={"rotation":float(rotation),"scale":float(scale)}
	return result

func read_transforms(key: String, data: Dictionary) -> Dictionary:
	if key.is_empty(): return {}
	var config := ConfigFile.new()
	if config.load(path)!=OK: return {}
	return validated_transforms(data,config.get_value(key,"transforms",{}))

func read_vegetation(key: String,data: Dictionary) -> Dictionary:
	if key.is_empty(): return {}
	var config := ConfigFile.new()
	if config.load(path)!=OK or not config.has_section(key): return VegetationConfig.starter_mix(data)
	# A previous world configuration with no category recipe requested the
	# legacy forest. Do not silently overwrite it on upgrade.
	return VegetationConfig.validated(data,VegetationConfig.migrate_saved(config.get_value(key,"vegetation_mix",{})))

func read_render(key: String) -> Dictionary:
	var config:=ConfigFile.new()
	if key.is_empty() or config.load(path)!=OK: return RenderConfig.defaults()
	if config.has_section_key(key,"render_settings"):
		return RenderConfig.validated(config.get_value(key,"render_settings",{}))
	return RenderConfig.migrate_grass(config.get_value(key,"grass_settings",{}))

func read_pack(key: String) -> String:
	var config:=ConfigFile.new()
	if key.is_empty() or config.load(path)!=OK: return "default"
	var value: Variant=config.get_value(key,"asset_pack","default")
	return value if value is String else "default"

func read_scale(key: String) -> float:
	var config:=ConfigFile.new()
	if key.is_empty() or config.load(path)!=OK: return 1.0
	return WorldScale.validated(config.get_value(key,"world_scale",1.0))

func read_height_scale(key: String) -> float:
	var config:=ConfigFile.new()
	if key.is_empty() or config.load(path)!=OK: return 1.0
	return WorldScale.validated_height(config.get_value(key,"height_scale",1.0))

func write(key: String, choices: Dictionary, profile := "original", transforms := {}, vegetation_mix := {}, render_settings := {}, pack := "default", world_scale := 1.0, height_scale := 1.0) -> bool:
	if key.is_empty(): return false
	var config := ConfigFile.new()
	config.load(path)
	# Bound the local cache. Updating a world makes it the newest entry.
	if config.has_section(key): config.erase_section(key)
	while config.get_sections().size()>=LIMIT:
		config.erase_section(config.get_sections()[0])
	config.set_value(key,"asset_pack",pack)
	config.set_value(key,"world_scale",WorldScale.validated(world_scale))
	config.set_value(key,"height_scale",WorldScale.validated_height(height_scale))
	config.set_value(key,"choices",choices)
	config.set_value(key,"profile",profile)
	config.set_value(key,"transforms",transforms)
	config.set_value(key,"vegetation_mix",vegetation_mix)
	config.set_value(key,"render_settings",RenderConfig.validated(render_settings))
	return config.save(path)==OK
