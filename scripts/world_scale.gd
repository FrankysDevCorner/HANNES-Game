extends RefCounted
## Local Game preference; source world coordinates remain normalized.
const MAX_SIDE := 1000.0
const MAX_RELIEF := 1000.0
const MIN_HEIGHT_FACTOR := 0.25
const MAX_HEIGHT_FACTOR := 10.0

static func validated_height(value: Variant) -> float:
	if not (value is float or value is int): return 1.0
	var factor:=float(value)
	return factor if is_finite(factor) and factor>=MIN_HEIGHT_FACTOR and factor<=MAX_HEIGHT_FACTOR else 1.0

static func max_height_factor(relief: float) -> float:
	return minf(MAX_HEIGHT_FACTOR,MAX_RELIEF/relief) if relief>0.0 else MAX_HEIGHT_FACTOR

static func fits_height(relief: float,factor: float) -> bool:
	return is_finite(relief) and relief>=0.0 and factor==validated_height(factor) and relief*factor<=MAX_RELIEF+.0001

static func height_at(y: float,base: float,factor: float) -> float:
	return base+(y-base)*factor

static func validated(value: Variant) -> float:
	if not (value is float or value is int): return 1.0
	var factor := float(value)
	return factor if is_finite(factor) and factor>=1.0 and factor<=500.0 else 1.0

static func fits(size: Vector2,factor: float) -> bool:
	return factor==validated(factor) and size.x>0 and size.y>0 and maxf(size.x,size.y)*factor<=MAX_SIDE+.0001

static func scale_paths(paths: Array,factor: float) -> Array:
	var result := []
	for path in paths:
		var record: Dictionary=path.duplicate(false)
		record.width=float(record.width)*factor
		record.shoulder=float(record.shoulder)*factor
		result.append(record)
	return result

static func apply_metadata(spec: Dictionary,factor: float,height_factor:=1.0,base:=0.0) -> void:
	if factor!=1.0:
		if spec.has("rivers"): spec.rivers=scale_paths(spec.rivers,factor)
		for key in ["vegetation","vegetation_zones"]:
			if not spec.has(key) or not spec[key].has("roads"): continue
			var vegetation: Dictionary=spec[key].duplicate(false)
			vegetation.roads=scale_paths(vegetation.roads,factor)
			spec[key]=vegetation
	if height_factor==1.0: return
	if spec.has("water_level"):
		spec.water_level=height_at(float(spec.water_level),base,height_factor)
	if spec.has("water_bodies"):
		var bodies:=[]
		for body in spec.water_bodies:
			var record:Dictionary=body.duplicate(false)
			record.level=height_at(float(record.level),base,height_factor)
			bodies.append(record)
		spec.water_bodies=bodies
	if spec.has("rivers"):
		var rivers:=[]
		for river in spec.rivers:
			var record:Dictionary=river.duplicate(false)
			record.depth=float(record.depth)*height_factor
			rivers.append(record)
		spec.rivers=rivers

## A resize must not silently remove already placed authored structures.
static func missing_placement(old: Node3D,candidate: Node3D) -> String:
	for name in ["Buildings","Bridges","Water","Assets"]:
		var group:=old.get_node_or_null(name)
		if group==null: continue
		var next:=candidate.get_node_or_null(name)
		for placed in group.get_children():
			if next!=null:
				if name!="Assets" and next.has_node(str(placed.name)): continue
				if name=="Assets" and placed.has_meta("anchor_index"):
					var index: Variant=placed.get_meta("anchor_index")
					if next.get_children().any(func(node): return node.get_meta("anchor_index",-1)==index): continue
				elif name=="Assets" and next.has_node(str(placed.name)): continue
			return str(placed.name).replace("_"," ")
	return ""
