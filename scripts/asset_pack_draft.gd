extends RefCounted
## Unsaved authoring session. Never registers in the real catalog until Install.
const Packs=preload("res://scripts/asset_packs.gd")
const CustomModel=preload("res://scripts/custom_model.gd")
const Vegetation=preload("res://scripts/vegetation_config.gd")
const MAX_ENCODED:=8*1024*1024*4/3
const CATEGORIES:=Packs.CATEGORIES
var pack_manager: RefCounted
var manifest: Dictionary={"format":"hannes-asset-pack","version":3,"design":"ember-vale","style":"","id":"","name":"","author":"","license":"","notice":"","models":[],"replacements":{},"vegetation":{},"roles":{}}
var previews: Dictionary={}
var error:=""
var dirty:=false

func _init(manager: RefCounted) -> void:
	pack_manager=manager

static func slugify(value: String) -> String:
	var name:=""
	for c in value.to_lower():
		if c in "abcdefghijklmnopqrstuvwxyz0123456789": name+=c
		elif not name.is_empty() and not name.ends_with("-"): name+="-"
	name=name.left(40).trim_suffix("-")
	return name if not name.is_empty() else "model"

func metadata(key: String,value: String) -> void:
	if key=="style" and manifest.version<2: return
	if key=="design" and (manifest.version<3 or value not in Packs.DESIGNS): return
	if key in ["name","id","author","license","notice","style","design"] and manifest.get(key,"")!=value:
		manifest[key]=value
		dirty=true

func model(id: String) -> Dictionary:
	for m in manifest.models:
		if m.id==id: return m
	return {}

func reject(message: String) -> String:
	error=message
	return ""

# Start from portable data, never from the runtime's resolved pack.* IDs.
func reopen(bytes:PackedByteArray)->bool:
	if not pack_manager.validate_bytes(bytes):
		error=pack_manager.error
		return false
	var source:Dictionary=JSON.parse_string(bytes.get_string_from_utf8())
	var loaded:={}
	for m in source.get("models",[]):
		m.merge({"size_m":1.0,"size_axis":"longest","collision":"none"})
		var reader:=CustomModel.new()
		var raw:=Marshalls.base64_to_raw(m.glb)
		var data:=reader.prepare("model-"+m.glb.sha256_text(),raw)
		if data.is_empty():
			error=reader.error
			return false
		loaded[m.id]=data
	source.merge({"models":[],"replacements":{},"vegetation":{},"roles":{}})
	previews=loaded
	manifest=source
	dirty=false
	return true

func add_model(filename: String,bytes: PackedByteArray,replace_id:="") -> String:
	error=""
	var replacing:=not replace_id.is_empty()
	if replacing and model(replace_id).is_empty(): return reject("Choose a model to replace.")
	if not replacing and manifest.models.size()>=Packs.model_limit(manifest.version): return reject("Maximum %d models in this pack."%Packs.model_limit(manifest.version))
	if not filename.to_lower().ends_with(".glb") or bytes.is_empty() or bytes.size()>CustomModel.MAX_BYTES: return reject("Choose a self-contained GLB (maximum 4 MiB).")
	var encoded:=Marshalls.raw_to_base64(bytes)
	var length:=encoded.length()
	for m in manifest.models:
		if m.id!=replace_id: length+=m.glb.length()
	if length>MAX_ENCODED: return reject("Pack model data exceeds the 8 MiB authoring budget.")
	var validator:=CustomModel.new()
	var template:=validator.prepare("model-"+encoded.sha256_text(),bytes)
	if template.is_empty(): return reject(validator.error)
	var pixels:=int(template.pixels)
	var triangles:=int(template.triangles)
	for key in previews:
		if key==replace_id: continue
		var t:Dictionary=previews[key]
		pixels+=int(t.pixels)
		triangles+=int(t.triangles)
	if pixels>Packs.MAX_PIXELS or triangles>200000: return reject("Pack geometry or texture budget exceeded.")
	if replacing:
		var old:=model(replace_id)
		if Packs.fit_model(template,old.size_axis,old.size_m).is_empty():
			return reject("Replacement cannot be fitted on the chosen axis.")
		old.glb=encoded
		previews[replace_id]=template
		dirty=true
		return replace_id
	var name:=filename.get_file().get_basename().replace("_"," ").left(60)
	if name.strip_edges().is_empty(): name="Model"
	var base:=slugify(name)
	var id:=base
	var suffix:=2
	while not model(id).is_empty():
		id=base.left(36)+"-"+str(suffix)
		suffix+=1
	manifest.models.append({"id":id,"name":name,"category":"Props","size_m":1.0,"size_axis":"longest","collision":"none","glb":encoded})
	previews[id]=template
	dirty=true
	return id

func update_model(id: String,name: String,category: String,size: float,axis: String,collision: String) -> bool:
	error=""
	var m:=model(id)
	if m.is_empty() or not Packs.label_ok(name,60) or not category in CATEGORIES or not is_finite(size) or size<.05 or size>20 or not axis in ["longest","height"] or not collision in ["none","static","trunk"]:
		error="Invalid model metadata."
		return false
	if Packs.fit_model(previews[id],axis,size).is_empty():
		error="Model does not have a usable dimension for this scale axis."
		return false
	if m.name==name and m.category==category and m.size_m==size and m.size_axis==axis and m.collision==collision: return true
	m.name=name
	m.category=category
	m.size_m=size
	m.size_axis=axis
	m.collision=collision
	# Keep compatible mappings; drop only references invalidated by the category change.
	prune_mappings()
	dirty=true
	return true

func remove_model(id: String) -> void:
	for i in manifest.models.size():
		if manifest.models[i].id==id:
			manifest.models.remove_at(i)
			previews.erase(id)
			prune_mappings()
			dirty=true
			return

func rows() -> Array:
	var result: Array=[]
	for r in pack_manager.catalog.entries():
		if not str(r.id).begins_with("pack."): result.append(r)
	for m in manifest.models:
		result.append({"id":"local:"+m.id,"name":m.name,"category":m.category,"role":"prop" if m.category=="Props" else "vegetation","local":true})
	return result

func lookup_model(id: String) -> Dictionary:
	if id.begins_with("local:"):
		var m:=model(id.substr(6))
		if m.is_empty(): return {}
		return {"id":id,"name":m.name,"category":m.category,"role":"prop" if m.category=="Props" else "vegetation","local":true}
	if id.begins_with("pack."): return {}
	return pack_manager.catalog.entry(id)

func compatible(group: String,slot: String,target: String) -> bool:
	var r:=lookup_model(target)
	if r.is_empty(): return false
	match group:
		"replacements":
			var base: Dictionary=pack_manager.catalog.entry(slot)
			return (slot=="crate" or (not base.is_empty() and not slot.begins_with("pack."))) and (base.get("role")=="actor")== (r.role=="actor")
		"vegetation":
			return slot in Vegetation.CATEGORIES and Packs.scatter_model(r) and pack_manager.accepts_pool(manifest.version,slot,r.category)
		"roles":
			return Packs.ROLES.has(slot) and (r.role=="actor" if slot=="threat" else r.role=="prop")
	return false

func assignment(group: String,slot: String) -> Array:
	if not group in ["replacements","vegetation","roles"]: return []
	var v: Variant=manifest[group].get(slot)
	if v==null: return []
	return v.duplicate() if v is Array else [v]

func assign(group: String,slot: String,targets: Array) -> bool:
	error=""
	if not group in ["replacements","vegetation","roles"] or targets.size()>(Packs.POOL_LIMIT if group=="vegetation" else 1):
		error="Invalid mapping or too many selected assets."
		return false
	var seen:={}
	for id in targets:
		if not id is String or seen.has(id) or not compatible(group,slot,id):
			error="A selected asset is incompatible with this slot."
			return false
		seen[id]=true
	if targets.is_empty(): manifest[group].erase(slot)
	else: manifest[group][slot]=targets.duplicate() if group=="vegetation" else targets[0]
	dirty=true
	return true

func prune_mappings() -> void:
	for group in ["replacements","vegetation","roles"]:
		for slot in manifest[group].keys():
			var valid: Array=[]
			for id in assignment(group,slot):
				if compatible(group,slot,id): valid.append(id)
			if valid.is_empty(): manifest[group].erase(slot)
			else: manifest[group][slot]=valid if group=="vegetation" else valid[0]

func auto_pools() -> int:
	# Add imported categorized models without discarding existing user selections.
	var added:=0
	for m in manifest.models:
		if m.category=="Props": continue
		var ids:=assignment("vegetation",m.category)
		var ref: String="local:"+m.id
		if not ref in ids and ids.size()<Packs.POOL_LIMIT:
			ids.append(ref)
			assign("vegetation",m.category,ids)
			added+=1
	return added

func preview(id: String) -> Dictionary:
	var m:=model(id)
	if m.is_empty(): return {}
	return Packs.fit_model(previews[id],m.size_axis,float(m.size_m))

func build_bytes(validate := true) -> PackedByteArray:
	error=""
	var data:=JSON.stringify(manifest).to_utf8_buffer()
	if validate and not pack_manager.validate_bytes(data):
		error=pack_manager.error
		return PackedByteArray()
	return data
