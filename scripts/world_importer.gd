extends RefCounted
## Pure data importer. Never extracts archive paths or loads scripts/resources from imports.
const CustomModel = preload("res://scripts/custom_model.gd")
const PlacementAsset = preload("res://scripts/placement_asset.gd")
const GLBReader = preload("res://scripts/glb_reader.gd")
const MAX_GLB_BYTES := GLBReader.MAX_BYTES
const MAX_SIDE := 513
const MAX_BYTES := 32 * 1024 * 1024
const MAX_FEATURES := 64
var error := ""

func fail(message: String) -> Dictionary:
	error = message
	return {}

func number(v: Variant, low: float, high: float) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and float(v) >= low and float(v) <= high

func point(v: Variant) -> bool:
	return v is Array and v.size() == 2 and number(v[0], 0, 1) and number(v[1], 0, 1)

func parse_manifest(m: Variant, bytes: PackedByteArray) -> Dictionary:
	if not m is Dictionary or m.get("format") != "hannes-game-world" or m.get("version") != 1:
		return fail("Unsupported world format/version.")
	var t: Variant = m.get("terrain")
	if not t is Dictionary:
		return fail("Missing terrain declaration.")
	for key in ["width", "height"]:
		if not number(t.get(key), 2, MAX_SIDE) or float(t[key]) != floorf(float(t[key])):
			return fail("Terrain resolution must be 2–513 samples per axis.")
	for key in ["size_x", "size_z"]:
		if not number(t.get(key), 20, 1000):
			return fail("Terrain dimensions must be 20–1000 metres.")
	if not number(t.get("height_scale"), 0.1, 200) or not number(t.get("height_offset"), -200, 200):
		return fail("Invalid elevation scale or offset.")
	var w := int(t.width)
	var h := int(t.height)
	if bytes.size() != w * h * 4:
		return fail("Float32 payload size does not match the terrain.")
	var samples := bytes.to_float32_array()
	for value in samples:
		if not is_finite(value) or absf(value) > 4:
			return fail("Invalid height sample (expected finite values within ±4).")
	var result := features(m)
	if not result.is_empty():
		result["samples"] = samples
	return result

func features(m: Dictionary, allow_models := false) -> Dictionary:
	var buildings: Variant = m.get("buildings", [])
	var bridges: Variant = m.get("bridges", [])
	if not buildings is Array or not bridges is Array or buildings.size() + bridges.size() > MAX_FEATURES:
		return fail("Invalid or excessive feature list.")
	for b in buildings:
		if not b is Dictionary or not point(b.get("center")) or not number(b.get("width"), 3, 40) or not number(b.get("depth"), 3, 40) or not number(b.get("rotation", 0), -180, 180):
			return fail("Invalid building pad.")
	for b in bridges:
		if not b is Dictionary or not point(b.get("a")) or not point(b.get("b")) or not number(b.get("width"), 1.5, 10):
			return fail("Invalid bridge anchors.")
	var models: Variant = m.get("models",[])
	if not models is Array or models.size()>CustomModel.MAX_MODELS or (not allow_models and not models.is_empty()):
		return fail("Custom GLB models require a supported world ZIP.")
	var declared := {}
	for model in models:
		if not model is Dictionary or model.size()!=2 or not CustomModel.valid_id(model.get("id")) or not model.get("name") is String or model.name.strip_edges().is_empty() or model.name.length()>80 or declared.has(model.id):
			return fail("Invalid or duplicate model declaration.")
		declared[model.id]=model.name
	# Building models use the same content-addressed pool as custom props.
	var used := {}
	var clean_buildings: Array = []
	for b in buildings:
		var record := {"center":b.center,"width":b.width,"depth":b.depth,"rotation":b.get("rotation",0)}
		if b.has("model"):
			if not allow_models or not CustomModel.valid_id(b.model) or not declared.has(b.model):
				return fail("Invalid or missing custom Building Pad model.")
			record["model"]=b.model
			used[b.model]=true
		clean_buildings.append(record)
	var clean_bridges: Array = []
	for b in bridges:
		var record := {"a":b.a,"b":b.b,"width":b.width}
		if b.has("model"):
			if not allow_models or not CustomModel.valid_id(b.model) or not declared.has(b.model):
				return fail("Invalid or missing custom Bridge Anchors model.")
			if b.get("axis","Auto") not in ["Auto","X","Z"] or (b.has("deck") and not number(b.deck,0,1)):
				return fail("Invalid custom bridge fitting settings.")
			record["model"]=b.model
			record["axis"]=b.get("axis","Auto")
			if b.has("deck"):
				record["deck"]=b.deck
			used[b.model]=true
		elif b.has("axis") or b.has("deck"):
			return fail("Custom bridge fitting settings require a model.")
		clean_bridges.append(record)
	var assets: Variant = m.get("assets", [])
	if not assets is Array or assets.size()>PlacementAsset.MAX_ASSETS:
		return fail("Invalid or excessive Asset Placement list.")
	var clean_assets: Array = []
	for a in assets:
		if not a is Dictionary or not point(a.get("center")) or not number(a.get("rotation"),-180,180) or not number(a.get("scale"),.25,4):
			return fail("Invalid placed asset (catalog ID, position, rotation or scale).")
		var asset_id: Variant = a.get("id",PlacementAsset.DEFAULT_ANCHOR_ASSET)
		if not asset_id is String or not (PlacementAsset.valid_id(asset_id) or declared.has(asset_id)):
			return fail("Invalid placed asset (catalog ID, position, rotation or scale).")
		clean_assets.append({"id":asset_id,"center":a.center,"rotation":a.rotation,"scale":a.scale,"neutral_anchor":not a.has("id")})
		if declared.has(asset_id):
			used[asset_id]=true
	if used.size()!=declared.size():
		return fail("Unused or missing custom model declaration.")
	var rivers: Variant = m.get("rivers", [])
	if not rivers is Array or rivers.size()>16:
		return fail("Invalid or excessive river list.")
	var stations := 0
	for river in rivers:
		if not river is Dictionary or not river.get("points") is Array or not number(river.get("width"),0.002,1000) or not number(river.get("shoulder"),0,500) or not number(river.get("depth"),0.000001,50):
			return fail("Invalid river declaration.")
		var path: Array = river.points
		stations += path.size()
		if path.size()<2 or path.size()>257 or stations>4096:
			return fail("Invalid or excessive river stations.")
		for i in path.size():
			if not point(path[i]) or (i>0 and path[i]==path[i-1]):
				return fail("Invalid river path point.")
	var water_bodies: Variant = m.get("water_bodies", [])
	if not water_bodies is Array or water_bodies.size() > 32:
		return fail("Invalid or excessive water body list.")
	var rect_count := 0
	for body in water_bodies:
		if not body is Dictionary or not number(body.get("level"),-100000,100000) or not body.get("rects") is Array:
			return fail("Invalid water body declaration.")
		var rects: Array = body.rects
		rect_count += rects.size()
		if rects.is_empty() or rect_count > 16384:
			return fail("Invalid or excessive water surface rectangles.")
		for rect in rects:
			if not rect is Array or rect.size()!=4 or not number(rect[0],0,1) or not number(rect[1],0,1) or not number(rect[2],0,1) or not number(rect[3],0,1) or float(rect[2])<=float(rect[0]) or float(rect[3])<=float(rect[1]):
				return fail("Invalid water surface rectangle.")
	if m.has("water_level") and not number(m.water_level,-100000,100000):
		return fail("Invalid horizontal water elevation.")
	if m.has("vegetation") and m.has("vegetation_zones"):
		return fail("Choose either automatic or controlled vegetation.")
	if m.has("vegetation") or m.has("vegetation_zones"):
		var controlled := m.has("vegetation_zones")
		var vegetation: Variant = m.get("vegetation_zones",m.get("vegetation"))
		if not vegetation is Dictionary or not number(vegetation.get("seed"),0,2147483647) or float(vegetation.seed)!=floorf(float(vegetation.seed)) or not vegetation.get("roads") is Array or vegetation.roads.size()>32:
			return fail("Invalid vegetation declaration.")
		var road_points := 0
		for road in vegetation.roads:
			if not road is Dictionary or not road.get("points") is Array or not number(road.get("width"),0.000001,1000) or not number(road.get("shoulder"),0,500):
				return fail("Invalid vegetation road clearance.")
			var path: Array = road.points
			road_points += path.size()
			if path.size()<2 or road_points>8192:
				return fail("Invalid or excessive vegetation road points.")
			for i in path.size():
				if not point(path[i]) or (i>0 and path[i]==path[i-1]):
					return fail("Invalid vegetation road point.")
		if controlled:
			if not vegetation.get("zones") is Array or vegetation.zones.size()>64 or vegetation.zones.is_empty():
				return fail("Invalid vegetation zones.")
			var cells := 0
			var base64_pattern := RegEx.new()
			base64_pattern.compile("^[A-Za-z0-9+/]*={0,2}$")
			for zone in vegetation.zones:
				if not zone is Dictionary or not zone.get("bounds") is Array or zone.bounds.size()!=4 or not point([zone.bounds[0],zone.bounds[1]]) or not point([zone.bounds[2],zone.bounds[3]]) or float(zone.bounds[2])<=float(zone.bounds[0]) or float(zone.bounds[3])<=float(zone.bounds[1]):
					return fail("Invalid vegetation zone bounds.")
				for key in ["width","height"]:
					if not number(zone.get(key),2,256) or float(zone[key])!=floorf(float(zone[key])):
						return fail("Invalid vegetation mask dimensions.")
				var n := int(zone.width)*int(zone.height)
				cells+=n
				if cells>1048576 or not zone.get("weights") is String or zone.weights.length()!=4*ceili(n/3.0) or base64_pattern.search(zone.weights)==null:
					return fail("Invalid or excessive vegetation mask.")
				var padding := (3-n%3)%3
				if zone.weights.count("=")!=padding:
					return fail("Invalid vegetation mask padding.")
				var decoded := Marshalls.base64_to_raw(zone.weights)
				if decoded.size()!=n or Marshalls.raw_to_base64(decoded)!=zone.weights:
					return fail("Invalid vegetation mask encoding.")
		elif vegetation.has("zones"):
			return fail("Controlled vegetation requires vegetation_zones.")
	var spawn: Variant = m.get("spawn", [0.5, 0.5])
	if not point(spawn):
		return fail("Invalid spawn position.")
	if m.has("auto_spawn_view") and not m.auto_spawn_view is bool:
		return fail("Invalid automatic spawn view.")
	if not number(m.get("spawn_yaw",0), -180, 180):
		return fail("Invalid spawn yaw.")
	var title: Variant = m.get("name", "Imported world")
	if not title is String:
		return fail("Invalid world name.")
	var result: Dictionary = m.duplicate(true)
	for internal in ["game_vegetation_mix","game_vegetation_pools","game_vegetation_template","game_grass_settings","game_render_settings","game_world_scale","game_height_scale"]: result.erase(internal)
	result["buildings"] = clean_buildings
	result["bridges"] = clean_bridges
	result["assets"] = clean_assets
	result["models"] = models
	result.erase("model_templates")
	result["rivers"] = rivers
	result["water_bodies"] = water_bodies
	result["spawn"] = spawn
	result["name"] = title.left(80)
	error = ""
	return result

func read_path(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return fail("File not found.")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > (MAX_GLB_BYTES if path.get_extension().to_lower() in ["glb","zip"] else MAX_BYTES):
		return fail("File exceeds the import limit.")
	var data := file.get_buffer(file.get_length())
	file.close()
	return read_bytes(data, path.get_file())

func read_bytes(data: PackedByteArray, filename: String) -> Dictionary:
	if data.is_empty() or data.size() > (MAX_GLB_BYTES if filename.get_extension().to_lower() in ["glb","zip"] else MAX_BYTES):
		return fail("Empty or oversized file.")
	if filename.get_extension().to_lower() == "glb":
		return parse_glb({"format":"hannes-game-world","version":2,"geometry":"glb","name":filename.get_basename()},data)
	if filename.get_extension().to_lower() == "png":
		return read_png(data, filename)
	if filename.get_extension().to_lower() != "zip":
		return fail("Choose a world ZIP, GLB or grayscale PNG.")
	# Bound central-directory expanded sizes before asking ZIPReader to inflate.
	if not zip_budget(data,MAX_GLB_BYTES):
		return fail("Unsupported or oversized ZIP directory.")
	var path := "user://incoming_world.zip"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return fail("Cannot open temporary import file.")
	f.store_buffer(data)
	f.close()
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		DirAccess.remove_absolute(path)
		return fail("Invalid ZIP.")
	var result: Dictionary
	if zip.get_files().has("terrain.glb") and zip.get_files().has("world.json"):
		result = read_zip(zip)
	elif not zip_budget(data,MAX_BYTES):
		result = fail("Non-GLB ZIP exceeds the 32 MiB expanded budget.")
	else:
		result = read_zip(zip)
	zip.close()
	DirAccess.remove_absolute(path)
	return result

func zip_budget(data: PackedByteArray, limit := MAX_BYTES) -> bool:
	# Standard single-disk ZIP only, no ZIP64, no encrypted entries.
	var end := data.size() - 22
	while end >= maxi(0, data.size() - 65557):
		if data.decode_u32(end) == 0x06054b50 and end + 22 + data.decode_u16(end + 20) == data.size():
			break
		end -= 1
	if end < 0 or end < data.size() - 65557:
		return false
	var count := data.decode_u16(end + 10)
	var cursor := data.decode_u32(end + 16)
	var directory_size := data.decode_u32(end + 12)
	if data.decode_u16(end + 4) != 0 or data.decode_u16(end + 6) != 0 or data.decode_u16(end + 8) != count or count > 256 or cursor + directory_size != end:
		return false
	var total := 0
	for i in count:
		if cursor + 46 > end or data.decode_u32(cursor) != 0x02014b50:
			return false
		if data.decode_u16(cursor + 8) & 1:
			return false
		total += data.decode_u32(cursor + 24)
		if total > limit:
			return false
		cursor += 46 + data.decode_u16(cursor + 28) + data.decode_u16(cursor + 30) + data.decode_u16(cursor + 32)
	return cursor == end

func read_zip(zip: ZIPReader) -> Dictionary:
	var files := zip.get_files()
	if files.has("world.json") and files.has("terrain.glb"):
		if files.has("terrain.f32"):
			return fail("Choose exactly one terrain representation.")
		var result := parse_glb(JSON.parse_string(zip.read_file("world.json").get_string_from_utf8()),zip.read_file("terrain.glb"),true)
		if result.is_empty():
			return result
		return load_models(zip,result)
	if files.has("world.json") and files.has("terrain.f32"):
		var m: Variant = JSON.parse_string(zip.read_file("world.json").get_string_from_utf8())
		return parse_manifest(m, zip.read_file("terrain.f32"))
	if files.has("manifest.json"):
		return read_studio(zip, files)
	return fail("ZIP has neither a world manifest nor a supported Studio node manifest.")

func read_studio(zip: ZIPReader, files: PackedStringArray) -> Dictionary:
	var m: Variant = JSON.parse_string(zip.read_file("manifest.json").get_string_from_utf8())
	if not m is Dictionary or m.get("format") != "hannes-export-manifest" or m.get("version") != 1 or m.get("assetType") != "node-output" or not m.get("ports") is Array:
		return fail("Only Studio All outputs (ZIP) heightmap packages are supported in R0.")
	for port in m.ports:
		if not port is Dictionary or port.get("id") not in ["terrain", "heightmap"] or port.get("status") != "exported":
			continue
		var path: Variant = port.get("resultFile")
		if not path is String or not files.has(path):
			continue
		var r: Variant = JSON.parse_string(zip.read_file(path).get_string_from_utf8())
		if not r is Dictionary or not r.get("data") is Dictionary:
			continue
		var ref: Dictionary = r.data
		if ref.get("type") != "Float32Array" or ref.get("byteOrder") != "little-endian" or not ref.get("file") is String or not files.has(ref.file):
			continue
		var spec := basic_manifest(str(m.get("name", "Studio terrain")), r.get("width"), r.get("height"))
		return parse_manifest(spec, zip.read_file(ref.file))
	return fail("Studio package contains no supported Float32 heightmap.")

func basic_manifest(title: String, w: Variant, h: Variant) -> Dictionary:
	return {"format":"hannes-game-world","version":1,"name":title,"terrain":{"width":w,"height":h,"size_x":200.0,"size_z":200.0,"height_scale":40.0,"height_offset":-20.0},"spawn":[0.5,0.5]}

func big32(data: PackedByteArray, offset: int) -> int:
	return (int(data[offset]) << 24) | (int(data[offset+1]) << 16) | (int(data[offset+2]) << 8) | int(data[offset+3])

func paeth(a: int, b: int, c: int) -> int:
	var p := a+b-c
	var pa := absi(p-a)
	var pb := absi(p-b)
	var pc := absi(p-c)
	return a if pa <= pb and pa <= pc else (b if pb <= pc else c)

func read_png(data: PackedByteArray, filename: String) -> Dictionary:
	# PNG grayscale samples are data, not color: preserve 16-bit integers exactly.
	if data.size() < 33 or data.slice(0,8) != PackedByteArray([137,80,78,71,13,10,26,10]) or big32(data,8) != 13 or data.slice(12,16).get_string_from_ascii() != "IHDR":
		return fail("Invalid PNG.")
	var w := big32(data,16)
	var h := big32(data,20)
	if w < 2 or h < 2 or w > MAX_SIDE or h > MAX_SIDE:
		return fail("PNG resolution must be 2–513 samples per axis.")
	var depth := int(data[24])
	if depth not in [8,16] or data[25] != 0 or data[26] != 0 or data[27] != 0 or data[28] != 0:
		return fail("Use non-interlaced 8/16-bit grayscale PNG or Float32 ZIP.")
	var compressed := PackedByteArray()
	var cursor := 33
	var ended := false
	while cursor+12 <= data.size():
		var length := big32(data,cursor)
		if length < 0 or cursor+12+length > data.size():
			return fail("Invalid PNG chunk length.")
		var kind := data.slice(cursor+4,cursor+8).get_string_from_ascii()
		if kind == "IDAT":
			compressed.append_array(data.slice(cursor+8,cursor+8+length))
		elif kind == "IEND":
			ended = length == 0
			break
		cursor += 12+length
	if not ended or compressed.is_empty():
		return fail("Incomplete PNG.")
	# Native decode validates PNG structure and CRC; numeric sample extraction below
	# avoids the native image's 16-to-8-bit conversion.
	var check_image := Image.new()
	if check_image.load_png_from_buffer(data) != OK:
		return fail("Cannot decode PNG.")
	var bpp := int(depth/8)
	var stride := w*bpp
	var expected := h*(stride+1)
	var raw := compressed.decompress(expected,FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != expected:
		return fail("Invalid PNG scanline length.")
	var previous := PackedByteArray()
	previous.resize(stride)
	var values := PackedFloat32Array()
	values.resize(w*h)
	for y in h:
		var filter := int(raw[y*(stride+1)])
		if filter > 4:
			return fail("Invalid PNG scanline filter.")
		var line := PackedByteArray()
		line.resize(stride)
		for x in stride:
			var a := int(line[x-bpp]) if x >= bpp else 0
			var b := int(previous[x])
			var c := int(previous[x-bpp]) if x >= bpp else 0
			var predictor: int = [0,a,b,(a+b)/2,paeth(a,b,c)][filter]
			line[x] = (int(raw[y*(stride+1)+1+x])+int(predictor)) & 255
		for x in w:
			values[y*w+x] = float((int(line[x*2])<<8)|int(line[x*2+1]))/65535.0 if depth==16 else float(line[x])/255.0
		previous = line
	return parse_manifest(basic_manifest(filename.get_basename(),w,h),values.to_byte_array())

func load_models(zip: ZIPReader, result: Dictionary) -> Dictionary:
	if result.models.is_empty():
		return result
	var files := zip.get_files()
	var expected := ["world.json","terrain.glb"]
	var total := 0
	var pixels := 0
	var templates := {}
	for m in result.models:
		var path := "models/"+str(m.id)+".glb"
		expected.append(path)
		if files.count(path)!=1:
			return fail("Missing or duplicate custom model: "+str(m.name))
		var bytes := zip.read_file(path)
		total+=bytes.size()
		if total>CustomModel.MAX_TOTAL:
			return fail("Custom GLB payload exceeds 12 MiB.")
		var loader := CustomModel.new()
		var model := loader.prepare(m.id,bytes)
		if model.is_empty():
			return fail(str(m.name)+": "+loader.error)
		pixels+=int(model.pixels)
		if pixels>32*1024*1024:
			return fail("Custom model texture budget exceeded.")
		model["name"]=m.name
		templates[m.id]=model
	if files.size()!=expected.size():
		return fail("Unexpected or duplicate custom model archive entry.")
	for path in files:
		if not expected.has(path):
			return fail("Unexpected custom model archive entry.")
	var triangles := 0
	var meshes := 0
	for a in result.assets:
		if templates.has(a.id):
			var model: Dictionary = templates[a.id]
			triangles+=int(model.triangles)
			meshes+=int(model.meshes)
			if triangles>CustomModel.MAX_WORLD_TRIANGLES or meshes>CustomModel.MAX_WORLD_MESHES:
				return fail("Custom model world geometry budget exceeded.")
			a["footprint"]=model.footprint
			a["model_name"]=model.name
	for b in result.buildings+result.bridges:
		if b.has("model"):
			var model: Dictionary = templates[b.model]
			triangles+=int(model.triangles)
			meshes+=int(model.meshes)
			if triangles>CustomModel.MAX_WORLD_TRIANGLES or meshes>CustomModel.MAX_WORLD_MESHES:
				return fail("Custom model world geometry budget exceeded.")
	result["model_templates"]=templates
	return result

func parse_glb(m: Variant, data: PackedByteArray, allow_models := false) -> Dictionary:
	if not m is Dictionary or m.get("format") != "hannes-game-world" or m.get("version") != 2 or m.get("geometry") != "glb":
		return fail("Invalid GLB world manifest (version 2 required).")
	var reader := GLBReader.new()
	if not reader.validate(data,true):
		return fail(reader.error)
	var result := features(m,allow_models)
	if not result.is_empty():
		result["glb"] = data
	return result
