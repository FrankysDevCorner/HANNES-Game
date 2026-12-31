extends RefCounted
## Portable editable world, not a running-game checkpoint. Data-only ZIP.
const Importer=preload("res://scripts/world_importer.gd")
const Assets=preload("res://scripts/game_asset_library.gd")
const Choices=preload("res://scripts/asset_choices.gd")
const Packs=preload("res://scripts/asset_packs.gd")
const Vegetation=preload("res://scripts/vegetation_config.gd")
const Render=preload("res://scripts/vegetation_render_config.gd")
const Scale=preload("res://scripts/world_scale.gd")
const EnvProfiles=preload("res://scripts/environment_profiles.gd")
const Audio=preload("res://scripts/audio_profiles.gd")
const Rules=preload("res://scripts/game_rules.gd")
const Sounds=preload("res://scripts/sound_library.gd")
const MAX_BYTES:=200*1024*1024
const MAX_SETTINGS:=1024*1024
const WORLD_LIMIT:=128*1024*1024
const TEMP:="user://hannes-saved-world-incoming.zip"
var error:=""

func fail(message:String)->Dictionary:
	error=message
	return {}

static func encode(value:Variant)->Variant:
	if value is Color: return [value.r,value.g,value.b,value.a]
	if value is Dictionary:
		var result:={}
		for k in value: result[k]=encode(value[k])
		return result
	if value is Array:
		var result:=[]
		for item in value: result.append(encode(item))
		return result
	return value

static func same(a:Variant,b:Variant)->bool:
	if (a is float or a is int) and (b is float or b is int): return is_finite(float(a)) and float(a)==float(b)
	if typeof(a)!=typeof(b): return false
	if a is Dictionary:
		if a.size()!=b.size(): return false
		for k in a:
			if not b.has(k) or not same(a[k],b[k]): return false
		return true
	if a is Array:
		if a.size()!=b.size(): return false
		for i in a.size():
			if not same(a[i],b[i]): return false
		return true
	return a==b

static func decode_environment(raw:Variant)->Dictionary:
	if not raw is Dictionary: return {}
	var decoded:Dictionary=raw.duplicate(true)
	for k in EnvProfiles.BASE:
		if not EnvProfiles.BASE[k] is Color: continue
		var v:Variant=raw.get(k)
		if not v is Array or v.size()!=4: return {}
		for n in v:
			if not (n is float or n is int) or not is_finite(float(n)) or n<0 or n>1: return {}
		decoded[k]=Color(v[0],v[1],v[2],v[3])
	var clean:=EnvProfiles.validated(decoded)
	return clean if clean==decoded else {}

static func decode_rules(raw:Variant)->Dictionary:
	if not raw is Dictionary: return {}
	var decoded:Dictionary=raw.duplicate(true)
	if raw.has("atmospheres"):
		if not raw.atmospheres is Dictionary: return {}
		for mode in raw.atmospheres:
			var value:Variant=raw.atmospheres[mode]
			if value is Dictionary:
				var atmosphere:=decode_environment(value)
				if atmosphere.is_empty(): return {}
				decoded.atmospheres[mode]=atmosphere
	# R73 and earlier store four complete profiles. Upgrade only the new slot.
	if not decoded.has("ridge"): decoded.ridge=Rules.mode_defaults("ridge")
	var clean:=Rules.validated(decoded)
	return clean if same(encode(clean),encode(decoded)) else {}

static func sound_entry(slot:String)->String:
	return "sound-"+slot.replace("/","-")+".wav"

static func required_packs(pack:String,choices:Dictionary)->Array[String]:
	var ids:Array[String]=[]
	if pack not in ["default","wasteland"]: ids.append(pack)
	for id in choices.values():
		if id is String and id.begins_with("pack."):
			var parts:=str(id).split(".")
			if parts.size()==3 and not ids.has(parts[1]): ids.append(parts[1])
	ids.sort()
	return ids

func write(path:String,world:PackedByteArray,settings:Dictionary,library:RefCounted,sounds:Dictionary)->bool:
	error=""
	if world.is_empty() or world.size()>WORLD_LIMIT or not Sounds.valid_records(sounds):
		error="World or audio data is missing or exceeds its size limit."
		return false
	var manifest:Dictionary=encode(settings)
	manifest.merge({"format":"hannes-saved-world","version":1,"world_hash":Sounds.digest(world),"packs":{},"sounds":Sounds.manifest(sounds)},true)
	var files:Dictionary={"world.zip":world}
	for id in required_packs(settings.pack,settings.choices):
		var data:Variant=library.packs.packs.get(id,{}).get("source")
		if not data is PackedByteArray or data.is_empty() or data.size()>Packs.MAX_BYTES:
			error="Missing source data for asset pack: "+id
			return false
		manifest.packs[id]=Sounds.digest(data)
		files["pack-"+id+".hannespack"]=data
	for slot in sounds:
		files[sound_entry(slot)]=sounds[slot].bytes
	files["settings.json"]=JSON.stringify(manifest,"",true,true).to_utf8_buffer()
	var total:=0
	for bytes in files.values(): total+=bytes.size()
	if files["settings.json"].size()>MAX_SETTINGS or total>MAX_BYTES:
		error="Saved world exceeds the 200 MiB limit."
		return false
	var zip:=ZIPPacker.new()
	if zip.open(path)!=OK:
		error="Could not create saved world."
		return false
	var ok:=true
	for name in files:
		if zip.start_file(name)!=OK or zip.write_file(files[name])!=OK or zip.close_file()!=OK:
			ok=false
			break
	if zip.close()!=OK: ok=false
	if not ok or FileAccess.get_size(path)>MAX_BYTES:
		DirAccess.remove_absolute(path)
		error="Could not finish saved world ZIP."
		return false
	return true

# Inspect the bounded central directory before inflating any entry. No extraction.
func sizes(bytes:PackedByteArray)->Dictionary:
	if bytes.size()>MAX_BYTES or not Importer.new().zip_budget(bytes,MAX_BYTES): return {}
	var end:=bytes.size()-22
	while bytes.decode_u32(end)!=0x06054b50 or end+22+bytes.decode_u16(end+20)!=bytes.size(): end-=1
	var cursor:=bytes.decode_u32(end+16)
	var out:={}
	for i in bytes.decode_u16(end+10):
		var n:=bytes.decode_u16(cursor+28)
		var name:=bytes.slice(cursor+46,cursor+46+n).get_string_from_utf8()
		var size:=bytes.decode_u32(cursor+24)
		var cap:=0
		if name=="settings.json": cap=MAX_SETTINGS
		elif name=="world.zip": cap=WORLD_LIMIT
		elif name.begins_with("pack-") and name.ends_with(".hannespack") and Packs.slug(name.get_basename().substr(5)): cap=Packs.MAX_BYTES
		else:
			for slot in Sounds.slots():
				if name==sound_entry(slot):cap=Sounds.MAX_FILE
		if out.has(name) or size<=0 or size>cap: return {}
		out[name]=size
		cursor+=46+n+bytes.decode_u16(cursor+30)+bytes.decode_u16(cursor+32)
	return out

func read(bytes:PackedByteArray)->Dictionary:
	error=""
	var entries:=sizes(bytes)
	if not entries.has("settings.json") or not entries.has("world.zip"): return fail("Invalid or oversized saved world archive.")
	var file:=FileAccess.open(TEMP,FileAccess.WRITE)
	if file==null: return fail("Cannot open temporary saved world.")
	file.store_buffer(bytes)
	file.close()
	var zip:=ZIPReader.new()
	if zip.open(TEMP)!=OK:
		DirAccess.remove_absolute(TEMP)
		return fail("Invalid saved world ZIP.")
	var result:=decode_archive(zip,entries)
	zip.close()
	DirAccess.remove_absolute(TEMP)
	return result

func decode_archive(zip:ZIPReader,entries:Dictionary)->Dictionary:
	var m:Variant=JSON.parse_string(zip.read_file("settings.json").get_string_from_utf8())
	if not m is Dictionary or m.get("format")!="hannes-saved-world" or m.get("version")!=1: return fail("Unsupported saved world format/version.")
	var keys:=["format","version","world_hash","packs","sounds","pack","choices","transforms","profile","vegetation","rendering","scale","height","environment","audio","rules","mode"]
	if m.size()!=keys.size(): return fail("Invalid saved world settings.")
	for key in keys:
		if not m.has(key): return fail("Missing saved world field: "+key)
	if not m.pack is String or not Packs.slug(m.pack) or not m.choices is Dictionary or not m.packs is Dictionary or m.packs.size()>Packs.MAX_PACKS or not m.sounds is Dictionary or m.sounds.size()>Sounds.slots().size(): return fail("Invalid asset or sound settings.")
	if not same(required_packs(m.pack,m.choices),m.packs.keys()):
		# JSON sorts keys; do not rely on insertion order from other writers.
		var ids:Array=m.packs.keys()
		ids.sort()
		if not same(required_packs(m.pack,m.choices),ids): return fail("Missing or unexpected asset packs.")
	var expected:=["settings.json","world.zip"]
	var library:=Assets.new()
	for id in m.packs:
		if not Packs.slug(id): return fail("Invalid pack name.")
		var name:="pack-"+str(id)+".hannespack"
		expected.append(name)
		if not entries.has(name): return fail("Missing embedded pack: "+str(id))
		var raw:=zip.read_file(name)
		if raw.size()!=entries[name] or Sounds.digest(raw)!=m.packs[id] or library.packs.import_bytes(raw,false)!=id: return fail("Invalid embedded asset pack: "+str(id))
	var records:={}
	var sound_size:=0
	for slot in m.sounds:
		var item:Variant=m.sounds[slot]
		if slot not in Sounds.slots() or not item is Dictionary or not Sounds.valid_hash(item.get("hash")) or not item.get("name") is String: return fail("Invalid sound manifest.")
		var name:=sound_entry(slot)
		expected.append(name)
		if not entries.has(name): return fail("Missing embedded sound: "+slot)
		sound_size+=int(entries[name])
		if sound_size>Sounds.MAX_WORLD: return fail("Embedded sound budget exceeded.")
		var raw:=zip.read_file(name)
		if raw.size()!=entries[name] or Sounds.digest(raw)!=item.hash: return fail("Invalid sound hash: "+slot)
		var record:=Sounds.parse(slot,item.name,raw)
		if record.has("error") or record.hash!=item.hash: return fail("Invalid embedded sound: "+slot)
		records[slot]=record
	if entries.size()!=expected.size(): return fail("Unexpected saved world ZIP entry.")
	var world:=zip.read_file("world.zip")
	if world.size()!=entries["world.zip"] or Sounds.digest(world)!=m.world_hash: return fail("Invalid embedded terrain hash.")
	var importer:=Importer.new()
	var data:=importer.read_bytes(world,"Saved.world.zip")
	if data.is_empty() or not data.has("glb"): return fail("Saved terrain: "+importer.error)
	var choices:=Choices.validated(data,m.choices,library.catalog)
	var transforms:=Choices.validated_transforms(data,m.transforms)
	var vegetation:=Vegetation.validated(data,m.vegetation)
	var render_input:Variant=m.rendering
	if render_input is Dictionary and render_input.get("divisions") is Dictionary:
		render_input=render_input.duplicate(true)
		for category in render_input.divisions:
			var value:Variant=render_input.divisions[category]
			if (value is float or value is int) and is_finite(float(value)) and float(value)==floorf(float(value)) and int(value) in [1,2,4]:render_input.divisions[category]=int(value)
	var rendering:=Render.validated(render_input)
	var scale:=Scale.validated(m.scale)
	var height:=Scale.validated_height(m.height)
	var env:=decode_environment(m.environment)
	var audio_input:Variant=m.audio
	if audio_input is Dictionary and audio_input.get("modes") is Dictionary:
		audio_input=audio_input.duplicate(true)
		for mode in audio_input.modes:
			var normalized:=Audio.validated(audio_input.modes[mode])
			if same(normalized,audio_input.modes[mode]):audio_input.modes[mode]=normalized
	var audio:=Audio.validated_config(audio_input)
	var rules:=decode_rules(m.rules)
	if not library.packs.has_pack(m.pack) or m.profile not in ["original","stylized"]: return fail("Invalid saved asset pack or profile.")
	if not same(choices,m.choices): return fail("Invalid saved anchor choices.")
	if not same(transforms,m.transforms): return fail("Invalid saved anchor transforms.")
	if not same(vegetation,m.vegetation): return fail("Invalid saved vegetation settings.")
	if not same(rendering,m.rendering): return fail("Invalid saved rendering settings.")
	if not same(scale,m.scale) or not same(height,m.height): return fail("Invalid saved map scale.")
	if env.is_empty(): return fail("Invalid saved atmosphere.")
	if not same(audio,m.audio): return fail("Invalid saved audio settings.")
	if rules.is_empty(): return fail("Invalid saved mode rules or atmospheres.")
	if not (m.mode is int or m.mode is float) or m.mode!=floorf(m.mode) or m.mode<0 or m.mode>Rules.MODE_IDS.size() or (m.mode==5 and not m.rules.has("ridge")):return fail("Invalid saved game mode.")
	# Embedded packs win over same-ID local packs. No disk registration or
	# preference writes are performed by loading; unrelated local packs remain available.
	library.packs.load_local()
	return {"world":world,"data":data,"library":library,"pack":m.pack,"choices":choices,"transforms":transforms,"profile":m.profile,"vegetation":vegetation,"rendering":rendering,"scale":scale,"height":height,"environment":env,"audio":audio,"rules":rules,"mode":int(m.mode),"sounds":records}
