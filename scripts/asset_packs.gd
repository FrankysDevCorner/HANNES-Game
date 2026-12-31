extends RefCounted
## Local, data-only visual packs. Studio geometry and Game mechanics are unchanged.
const CustomModel = preload("res://scripts/custom_model.gd")
const VegetationConfig = preload("res://scripts/vegetation_config.gd")
const MAX_BYTES := 12 * 1024 * 1024
const LEGACY_MAX_MODELS:=16
const MAX_MODELS:=128
const DESIGNS:=["ember-vale","frost-relay","deadwood","rust-county","sunny-shores","signal-ridge"]
const POOL_LIMIT:=16
const CATEGORIES:=["Props"]+VegetationConfig.CATEGORIES
const MAX_PACKS := 8
const MAX_PIXELS := 8 * 1024 * 1024
const STORE := "user://asset-packs"
const ROLES := {"relay":"survival.radio","battery":"survival.battery_big","threat":"characters.zombie_smooth","weapon":"survival.pistol_1","ammo":"survival.matchbox","medkit":"survival.first_aid_kit","food":"survival.can_closed","water":"survival.water_bottle_1","wood":"survival.wood_log","camp":"survival.bonfire","campfire":"survival.bonfire_fire","survey_marker":"survival.compass_open"}
var catalog: RefCounted
var error := ""
var store := STORE
var deferred:=false
var packs := {
	"default":{"name":"Ember Vale","replacements":{},"vegetation":{},"roles":{}},
	"wasteland":{"name":"Wasteland","replacements":{"crate":"survival.trashcan"},"vegetation":{"Trees":["nature.dead_tree_1","nature.dead_tree_2","nature.dead_tree_3"],"Conifers":["nature.dead_tree_4","nature.dead_tree_5","nature.dead_tree_6"]},"roles":{"battery":"survival.battery_small","threat":"characters.zombie"}}
}

func _init(asset_catalog: RefCounted) -> void:
	catalog=asset_catalog

static func model_limit(version:int)->int:
	return LEGACY_MAX_MODELS if version==1 else (24 if version==2 else MAX_MODELS)

func design(pack:String)->String:
	var selected:Dictionary=packs.get(pack,{})
	if selected.has("design"): return selected.design
	return pack if pack in DESIGNS else ("deadwood" if pack=="wasteland" else "ember-vale")

# Catalog rocks also retain their legacy prop role for existing worlds.
static func scatter_model(row:Dictionary)->bool:
	return row.get("role")=="vegetation" or (row.get("category")=="Rocks" and str(row.get("id","")).begins_with("nature."))

func accepts_pool(version:int,slot:String,category:String)->bool:
	if slot not in VegetationConfig.CATEGORIES or category not in VegetationConfig.CATEGORIES: return false
	return slot==category if version>=2 else family(slot)==family(category)

# Report actual sources. A reference to a bundled model still mixes styles.
static func source_label(refs:Array)->String:
	if refs.is_empty(): return "Standard"
	var own:=0
	for ref in refs:
		if ref.begins_with("local:") or ref.begins_with("pack."): own+=1
	if own==0: return "Catalog"
	return "Pack" if own==refs.size() else "Mixed"

static func coverage(data:Dictionary)->Dictionary:
	var report:={"vegetation":0,"props":0,"other":[]}
	for group in ["vegetation","roles","replacements"]:
		var keys:Array=VegetationConfig.CATEGORIES if group=="vegetation" else (ROLES.keys() if group=="roles" else ["crate"])
		for slot in keys:
			if slot=="threat": continue
			var refs:Variant=data.get(group,{}).get(slot,[])
			var origin:=source_label(refs if refs is Array else [refs])
			if origin=="Pack": report["vegetation" if group=="vegetation" else "props"]+=1
			else: report.other.append(str(slot).replace("_"," ").capitalize()+" ("+origin+")")
	return report

func has_pack(id: String) -> bool:
	return packs.has(id)

func anchor(id: String, pack: String) -> String:
	return str(packs.get(pack,packs.default).replacements.get(id,id))

func pool(category: String, pack: String) -> Array:
	return packs.get(pack,packs.default).vegetation.get(category,[])

func role(slot: String, pack: String) -> String:
	return str(packs.get(pack,packs.default).roles.get(slot,ROLES.get(slot,"")))

static func slug(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length()>40: return false
	for c in value:
		if not c in "abcdefghijklmnopqrstuvwxyz0123456789-": return false
	return true

static func label_ok(value: Variant, max_len: int) -> bool:
	return value is String and not value.strip_edges().is_empty() and value.length()<=max_len

func fail(message: String) -> String:
	error=message
	return ""

func validate_bytes(bytes: PackedByteArray) -> bool:
	return not import_bytes(bytes,false,true).is_empty()

func import_bytes(bytes: PackedByteArray, persist := true, validate_only := false) -> String:
	error=""
	if bytes.is_empty() or bytes.size()>MAX_BYTES: return fail("Pack must be at most 12 MiB.")
	var p: Variant=JSON.parse_string(bytes.get_string_from_utf8())
	if not p is Dictionary or p.get("format")!="hannes-asset-pack" or (p.get("version")!=1 and p.get("version")!=2 and p.get("version")!=3): return fail("Expected a HANNES asset pack v1, v2 or v3.")
	var version:=int(p.version)
	if version==3 and p.get("design","ember-vale") not in DESIGNS: return fail("Choose a supported world design.")
	if version>=2 and (not p.get("style","") is String or p.get("style","").length()>60 or "\n" in p.get("style","") or "\r" in p.get("style","")): return fail("Style must be a short label.")
	for k in p:
		if k=="style" and version>=2: continue
		if k=="design" and version==3: continue
		if not k in ["format","version","id","name","author","license","notice","models","replacements","vegetation","roles"]: return fail("Unknown pack field.")
	if not slug(p.get("id")): return fail("Use a pack ID with 1–40 lowercase letters, digits or hyphens.")
	if not validate_only and packs.has(p.id): return fail("Pack ID already in use. Choose the installed pack or use a different ID.")
	if not validate_only and packs.size()>=MAX_PACKS+2: return fail("This device already has the maximum of eight custom packs.")
	if not label_ok(p.get("name"),60) or not label_ok(p.get("author"),120) or not label_ok(p.get("license"),120) or not label_ok(p.get("notice"),8000): return fail("Pack name, author, license and notice are required.")
	var models: Variant=p.get("models",[])
	if not models is Array or models.size()>model_limit(version): return fail("This pack supports up to %d models."%model_limit(version))
	var rows: Dictionary={}
	var decoded: Dictionary={}
	var pixels:=0
	var triangles:=0
	for m in models:
		if not m is Dictionary or not slug(m.get("id")) or not label_ok(m.get("name"),60): return fail("Invalid model ID or name.")
		for k in m:
			if not k in ["id","name","category","size_m","size_axis","collision","glb"]: return fail("Unknown model field.")
		var id: String="pack."+p.id+"."+m.id
		var cat: Variant=m.get("category")
		var axis: Variant=m.get("size_axis","longest")
		var size: Variant=m.get("size_m",1.0)
		var hint: Variant=m.get("collision","none")
		var encoded: Variant=m.get("glb")
		if rows.has(id) or not cat is String or not cat in CATEGORIES or not axis in ["longest","height"] or not (size is int or size is float) or not is_finite(float(size)) or float(size)<.05 or float(size)>20 or not hint in ["none","static","trunk"]: return fail("Invalid model metadata.")
		if not encoded is String or encoded.length()>ceilf(CustomModel.MAX_BYTES/3.0)*4: return fail("Invalid embedded GLB.")
		var raw:=Marshalls.base64_to_raw(encoded)
		if raw.is_empty() or Marshalls.raw_to_base64(raw)!=encoded: return fail("Invalid GLB encoding.")
		var validator:=CustomModel.new()
		var model:=validator.prepare("model-"+encoded.sha256_text(),raw)
		if model.is_empty(): return fail(str(m.name)+": "+validator.error)
		pixels+=int(model.pixels)
		triangles+=int(model.triangles)
		if pixels>MAX_PIXELS or triangles>200000: return fail("Pack geometry or texture budget exceeded.")
		var fitted:=fit_model(model,axis,float(size))
		if fitted.is_empty(): return fail("Model has no usable dimensions.")
		model=fitted
		decoded[id]=model
		rows[id]={"id":id,"name":m.name+" ("+p.name+")","category":cat,"role":"prop" if cat=="Props" else "vegetation","collision_hint":hint,"target_size_m":float(size),"size_axis":axis,"pack":p.id}
	var replacements: Variant=p.get("replacements",{})
	var vegetation: Variant=p.get("vegetation",{})
	var roles: Variant=p.get("roles",{})
	if not replacements is Dictionary or not vegetation is Dictionary or not roles is Dictionary or replacements.size()>120 or vegetation.size()>VegetationConfig.CATEGORIES.size() or roles.size()>ROLES.size(): return fail("Invalid pack mappings.")
	for id in replacements:
		var base: Dictionary=catalog.entry(id)
		var target:=resolve_reference(replacements[id],p.id,rows)
		if (id!="crate" and (base.is_empty() or id.begins_with("pack."))) or target.is_empty() or (base.get("role")=="actor")!=(target.role=="actor"): return fail("Invalid anchor replacement: "+str(id))
		replacements[id]=target.id
	for cat in vegetation:
		if not cat in VegetationConfig.CATEGORIES or not vegetation[cat] is Array or vegetation[cat].is_empty() or vegetation[cat].size()>POOL_LIMIT: return fail("Invalid vegetation pool.")
		for i in vegetation[cat].size():
			var target:=resolve_reference(vegetation[cat][i],p.id,rows)
			if target.is_empty() or not scatter_model(target) or not accepts_pool(version,cat,target.category): return fail("Incompatible vegetation category: "+str(cat))
			if version>=2 and target.id in vegetation[cat].slice(0,i): return fail("Duplicate model in "+str(cat))
			vegetation[cat][i]=target.id
	for slot in roles:
		var target:=resolve_reference(roles[slot],p.id,rows)
		if not ROLES.has(slot) or target.is_empty() or (target.role=="actor")!=(slot=="threat") or (slot!="threat" and target.role!="prop"): return fail("Incompatible gameplay role: "+str(slot))
		roles[slot]=target.id
	if validate_only: return p.id
	var path:String=store.path_join(p.id+".hannespack")
	if persist and FileAccess.file_exists(path): return fail("Pack ID already in use locally. Choose a different ID.")
	if persist and not deferred:
		if DirAccess.make_dir_recursive_absolute(store)!=OK: return fail("Cannot create local pack storage.")
		var f:=FileAccess.open(path,FileAccess.WRITE)
		if f==null: return fail("Cannot save pack locally.")
		f.store_buffer(bytes)
		if f.get_error()!=OK: return fail("Could not save pack.")
		f.close()
	for id in rows: catalog.register_external(rows[id],decoded[id])
	packs[p.id]={"version":version,"style":p.get("style",""),"name":p.name,"author":p.author,"license":p.license,"notice":p.notice,"replacements":replacements,"vegetation":vegetation,"roles":roles,"source":bytes,"digest":preload("res://scripts/sound_library.gd").digest(bytes)}
	if version==3: packs[p.id].design=p.get("design","ember-vale")
	if persist: packs[p.id].path=path
	return p.id

# Copy transforms, not the mesh resources. Identical vertex fit for Studio preview
# and installed assets, with ground pivot and metre-based scale.
static func fit_model(model: Dictionary, axis: String, size: float) -> Dictionary:
	var bounds:=AABB()
	var first:=true
	for r in model.records:
		for vertex in r.mesh.get_faces():
			var point: Vector3=r.transform*vertex
			bounds=AABB(point,Vector3.ZERO) if first else bounds.expand(point)
			first=false
	var denominator:=bounds.size.y if axis=="height" else maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
	if first or denominator<.00001: return {}
	var factor:=size/denominator
	var center:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	var fit:=Transform3D(Basis.from_scale(Vector3.ONE*factor),-center*factor)
	var result:=model.duplicate(false)
	var records: Array=[]
	for r in model.records:
		var record: Dictionary=r.duplicate(false)
		record.transform=fit*r.transform
		records.append(record)
	result.records=records
	result["bounds"]=AABB(Vector3(-bounds.size.x*.5,0,-bounds.size.z*.5)*factor,bounds.size*factor)
	return result

func resolve_reference(value: Variant, pack: String, rows: Dictionary) -> Dictionary:
	if not value is String: return {}
	if value.begins_with("local:"): return rows.get("pack."+pack+"."+value.substr(6),{})
	var row: Dictionary=catalog.entry(value)
	return row if not value.begins_with("pack.") else {}

func family(cat: String) -> String:
	for f in VegetationConfig.FAMILIES:
		if cat in VegetationConfig.FAMILIES[f]: return f
	return ""

func load_local() -> void:
	var dir:=DirAccess.open(store)
	if dir==null: return
	var files:=dir.get_files()
	for file in files:
		if not file.ends_with(".hannespack") or packs.size()>=MAX_PACKS+2: continue
		var f:=FileAccess.open(store.path_join(file),FileAccess.READ)
		if f==null or f.get_length()>MAX_BYTES: continue
		var id:=import_bytes(f.get_buffer(f.get_length()),false)
		if not id.is_empty(): packs[id].path=store.path_join(file)

func notices(pack: String, assigned: Dictionary) -> String:
	var ids: Array=[pack]
	for id in assigned.values():
		var row: Dictionary=catalog.entry(id)
		if str(id).begins_with("pack.") and row.has("pack") and not ids.has(row.pack): ids.append(row.pack)
	var result:=""
	for id in ids:
		var p: Dictionary=packs.get(id,{})
		if p.has("author"): result+="%s\nAuthor: %s\nLicense: %s\n%s\n\n"%[p.name,p.author,p.license,p.notice]
	return result
