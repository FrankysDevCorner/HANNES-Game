extends RefCounted
## World-wide renderer choices, independent of painted-zone recipes.
const Config = preload("res://scripts/vegetation_config.gd")
const DIVISIONS := [1,2,4]
const MODES := ["instanced","grass_only","baked"]

static func defaults() -> Dictionary:
	# The dummy renderer has no GPU buffers; headless legacy suites retain
	# the baked reference. Graphical Game defaults to instancing all types.
	var divisions:={}
	for category in Config.CATEGORIES: divisions[category]=1
	return {"mode":"baked" if DisplayServer.get_name()=="headless" else "instanced","divisions":divisions}

static func validated(value: Variant) -> Dictionary:
	var result := defaults()
	if value is Dictionary:
		if value.get("mode") in MODES: result.mode=value.mode
		var values: Variant=value.get("divisions")
		if values is Dictionary:
			for category in Config.CATEGORIES:
				if values.get(category) is int and values[category] in DIVISIONS:
					result.divisions[category]=values[category]
	return result

static func migrate_grass(value: Variant) -> Dictionary:
	var result:=defaults()
	if value is Dictionary:
		if value.get("mode") in ["instanced","baked"]: result.mode=value.mode
		if value.get("divisions") is int and value.divisions in DIVISIONS: result.divisions.Grass=value.divisions
	return result

static func instanced(settings: Dictionary,category: String) -> bool:
	return settings.mode=="instanced" or (settings.mode=="grass_only" and category=="Grass")
