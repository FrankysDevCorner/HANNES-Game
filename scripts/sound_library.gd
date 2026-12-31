extends RefCounted
## Local, bounded PCM16 WAV replacements. Only immutable canonical WAV bytes
## are persisted; the world mix stores a content hash and display name.
const LOOPS:=["wind","woodland","water","water_spatial","rain","night","unease"]
const EVENTS:=["landing","shot","reload","pickup","objective","failure","zombie","zombie_step","zombie_alert","zombie_swing"]
const SURFACES:=["grass","gravel","wood","hard"]
const MAX_FILE:=6*1024*1024
const MAX_WORLD:=12*1024*1024
const MAX_STORE:=96*1024*1024

static func slots() -> Array[String]:
	var result:Array[String]=[]
	for id in LOOPS: result.append(id)
	for surface in SURFACES:
		for i in range(1,4): result.append("footsteps/%s_%d"%[surface,i])
	for id in EVENTS: result.append("events/"+id)
	return result

static func is_loop(slot:String) -> bool:
	return slot in LOOPS

static func duration_limit(slot:String) -> float:
	if is_loop(slot): return 30.0
	return 2.0 if slot.begins_with("footsteps/") else 5.0

static func title(slot:String) -> String:
	if slot=="water_spatial": return "Ambience · Flowing water (3D)"
	if slot=="water": return "Ambience · Flowing water (2D)"
	if slot in LOOPS:
		var names:={"wind":"Wind","woodland":"Woodland birds","rain":"Rain","night":"Night insects","unease":"Uneasy forest"}
		return "Ambience · "+str(names.get(slot,slot.capitalize()))
	if slot.begins_with("footsteps/"): return "Footsteps · "+slot.get_file().replace("_"," ").capitalize()
	if slot.begins_with("events/zombie"):
		var names:={"zombie":"Growl","zombie_step":"Shuffling step","zombie_alert":"Spotted you","zombie_swing":"Attack wind-up"}
		return "Enemies · "+str(names.get(slot.get_file(),slot.get_file()))
	return "Events · "+slot.get_file().capitalize()

static func safe_name(name:String) -> String:
	return name.replace("\\","/").get_file().replace("\n"," ").replace("\r"," ").replace("\t"," ").strip_edges().left(96)

static func digest(bytes:PackedByteArray) -> String:
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

static func valid_hash(value:Variant) -> bool:
	if not value is String or value.length()!=64: return false
	for c in value:
		if c not in "0123456789abcdef": return false
	return true

static func wave_bytes(data:PackedByteArray,rate:int,channels:int) -> PackedByteArray:
	var result:=PackedByteArray()
	result.resize(44)
	result[0]=82;result[1]=73;result[2]=70;result[3]=70
	result.encode_u32(4,36+data.size())
	for i in 8: result[8+i]="WAVEfmt ".to_ascii_buffer()[i]
	result.encode_u32(16,16);result.encode_u16(20,1);result.encode_u16(22,channels)
	result.encode_u32(24,rate);result.encode_u32(28,rate*channels*2)
	result.encode_u16(32,channels*2);result.encode_u16(34,16)
	for i in 4: result[36+i]="data".to_ascii_buffer()[i]
	result.encode_u32(40,data.size());result.append_array(data)
	return result

static func failure(message:String) -> Dictionary:
	return {"error":message}

# Strict chunk-bounded PCM16 parser. Never passes arbitrary data to a codec.
static func parse(slot:String,name:String,bytes:PackedByteArray) -> Dictionary:
	if slot not in slots(): return failure("Unknown sound slot.")
	name=safe_name(name)
	if name.is_empty() or not name.to_lower().ends_with(".wav"): return failure("Choose a WAV file.")
	if bytes.size()<44 or bytes.size()>MAX_FILE: return failure("WAV must be nonempty and at most 6 MiB.")
	if bytes.slice(0,4).get_string_from_ascii()!="RIFF" or bytes.slice(8,12).get_string_from_ascii()!="WAVE" or bytes.decode_u32(4)!=bytes.size()-8: return failure("Invalid RIFF/WAVE length or signature.")
	var pos:=12
	var fmt:=-1
	var data_offset:=-1
	var data_size:=0
	var chunks:=0
	while pos<bytes.size():
		if pos+8>bytes.size() or chunks>=256: return failure("Invalid WAV chunk table.")
		chunks+=1
		var kind:=bytes.slice(pos,pos+4).get_string_from_ascii()
		var size:=bytes.decode_u32(pos+4)
		var start:=pos+8
		if size>bytes.size()-start or start+size+(size%2)>bytes.size(): return failure("Truncated WAV chunk.")
		if kind=="fmt ":
			if fmt!=-1 or size<16: return failure("Invalid or duplicate PCM format chunk.")
			fmt=start
		elif kind=="data":
			if data_offset!=-1: return failure("Duplicate PCM data chunk.")
			data_offset=start
			data_size=size
		pos=start+size+(size%2)
	if fmt<0 or data_offset<0: return failure("WAV needs format and data chunks.")
	var channels:=bytes.decode_u16(fmt+2)
	var rate:=bytes.decode_u32(fmt+4)
	if bytes.decode_u16(fmt)!=1 or bytes.decode_u16(fmt+14)!=16 or channels not in [1,2] or rate<8000 or rate>48000:
		return failure("Use uncompressed 16-bit PCM WAV, mono/stereo, 8–48 kHz.")
	if bytes.decode_u16(fmt+12)!=channels*2 or bytes.decode_u32(fmt+8)!=rate*channels*2 or data_size%(channels*2)!=0: return failure("Invalid PCM sample alignment.")
	var length:=float(data_size)/float(rate*channels*2)
	if length<.05 or length>duration_limit(slot): return failure("This slot accepts 0.05–%.0f seconds."%duration_limit(slot))
	var data:=bytes.slice(data_offset,data_offset+data_size)
	# Mono for positional water and all local/spatial one-shots.
	if channels==2 and (slot=="water_spatial" or not is_loop(slot)):
		var mono:=PackedByteArray()
		mono.resize(data.size()/2)
		for frame in range(0,data.size(),4):
			mono.encode_s16(frame/2,int((int(data.decode_s16(frame))+int(data.decode_s16(frame+2)))/2.0))
		data=mono
		channels=1
	var canonical:=wave_bytes(data,rate,channels)
	var clip:=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=rate
	clip.stereo=channels==2
	clip.data=data
	clip.loop_mode=AudioStreamWAV.LOOP_FORWARD if is_loop(slot) else AudioStreamWAV.LOOP_DISABLED
	if is_loop(slot):
		clip.loop_begin=0
		clip.loop_end=data.size()/(channels*2)
	return {"name":name,"hash":digest(canonical),"bytes":canonical,"stream":clip}

static func total_bytes(records:Dictionary) -> int:
	var total:=0
	for slot in records:
		var record:Variant=records[slot]
		if not record is Dictionary or not record.get("bytes") is PackedByteArray: return MAX_WORLD+1
		total+=record.bytes.size()
	return total

static func manifest(records:Dictionary) -> Dictionary:
	var result:={}
	for slot in records:
		var item:Variant=records[slot]
		if slot in slots() and item is Dictionary and valid_hash(item.get("hash")) and item.get("name") is String:
			result[slot]={"name":item.name,"hash":item.hash}
	return result

static func valid_records(records:Dictionary) -> bool:
	if records.size()>slots().size() or total_bytes(records)>MAX_WORLD or manifest(records).size()!=records.size(): return false
	for slot in records:
		var item:Dictionary=records[slot]
		if item.name!=safe_name(item.name) or item.name.is_empty() or not item.name.to_lower().ends_with(".wav") or not item.get("stream") is AudioStreamWAV or item.bytes.size()>MAX_FILE: return false
	return true

static func directory(profile_path:String) -> String:
	return profile_path+".sounds"

static func load_records(profile_path:String,raw:Variant) -> Dictionary:
	var result:={}
	if not raw is Dictionary: return result
	for slot in slots():
		var entry:Variant=raw.get(slot)
		if not entry is Dictionary or not valid_hash(entry.get("hash")) or not entry.get("name") is String: continue
		var path:=directory(profile_path)+"/"+str(entry.hash)+".wav"
		var f:=FileAccess.open(path,FileAccess.READ)
		if f==null or f.get_length()>MAX_FILE or total_bytes(result)+f.get_length()>MAX_WORLD: continue
		var data:=f.get_buffer(f.get_length())
		if digest(data)!=entry.hash: continue
		var item:=parse(slot,entry.name,data)
		if not item.has("error") and item.hash==entry.hash: result[slot]=item
	return result

static func store_records(profile_path:String,records:Dictionary) -> bool:
	if not valid_records(records): return false
	if records.is_empty(): return true
	var dir:=directory(profile_path)
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return false
	var access:=DirAccess.open(dir)
	if access==null: return false
	var size:=0
	for name in access.get_files():
		if name.ends_with(".wav") and valid_hash(name.get_basename()):
			var f:=FileAccess.open(dir+"/"+name,FileAccess.READ)
			if f!=null: size+=f.get_length()
	var pending:={}
	for slot in records:
		var item:Dictionary=records[slot]
		if digest(item.bytes)!=item.hash: return false
		var target:=dir+"/"+str(item.hash)+".wav"
		if FileAccess.file_exists(target):
			var f:=FileAccess.open(target,FileAccess.READ)
			if f==null or f.get_length()!=item.bytes.size() or digest(f.get_buffer(f.get_length()))!=item.hash: return false
		else: pending[target]=item.bytes
	for path in pending: size+=pending[path].size()
	if size>MAX_STORE: return false
	for path in pending:
		var tmp:=str(path)+".tmp"
		var f:=FileAccess.open(tmp,FileAccess.WRITE)
		if f==null: return false
		f.store_buffer(pending[path])
		f.flush()
		var ok:=f.get_error()==OK
		f.close()
		if not ok or DirAccess.rename_absolute(tmp,path)!=OK:
			DirAccess.remove_absolute(tmp)
			return false
	return true

# Only prune our own hash-named cache files, never imported originals.
# Caller passes the successfully saved config covering every world.
static func prune(profile_path:String,config:ConfigFile) -> void:
	var dir:=directory(profile_path)
	var access:=DirAccess.open(dir)
	if access==null: return
	var used:={}
	for section in config.get_sections():
		if not section.begins_with("world_"): continue
		var refs:Variant=config.get_value(section,"sounds",{})
		if refs is Dictionary:
			for item in refs.values():
				if item is Dictionary and valid_hash(item.get("hash")): used[item.hash]=true
	for name in access.get_files():
		if name.ends_with(".wav") and valid_hash(name.get_basename()) and not used.has(name.get_basename()): DirAccess.remove_absolute(dir+"/"+name)
