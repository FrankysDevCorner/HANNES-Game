extends RefCounted
## Static project-local model, validated separately from the terrain.
const GLBReader = preload("res://scripts/glb_reader.gd")
const MAX_BYTES := 4*1024*1024
const MAX_TOTAL := 12*1024*1024
const MAX_MODELS := 32
const MAX_TRIANGLES := 50000
const MAX_MESHES := 64
const MAX_WORLD_TRIANGLES := 500000
const MAX_WORLD_MESHES := 2048
var error := ""

static func valid_id(id: Variant) -> bool:
	if not id is String or id.length()!=70 or not id.begins_with("model-"):
		return false
	for c in id.substr(6):
		if not c in "0123456789abcdef":
			return false
	return true

func fail(message: String) -> Dictionary:
	error = "Custom GLB: "+message
	return {}

func prepare(id: String, data: PackedByteArray) -> Dictionary:
	if data.size()>MAX_BYTES or data.size()<28 or "model-"+Marshalls.raw_to_base64(data).sha256_text()!=id:
		return fail("invalid size or content ID.")
	var reader := GLBReader.new()
	if not reader.validate(data):
		return fail(reader.error)
	var json_size := data.decode_u32(12)
	if json_size>1024*1024:
		return fail("model JSON is too large.")
	var j: Dictionary = JSON.parse_string(data.slice(20,20+json_size).get_string_from_utf8())
	var bin_start := 28+json_size
	# No import extensions, arbitrary URIs or runtime-generated scene features.
	var stack: Array = [j]
	var budget := 0
	while not stack.is_empty():
		var v: Variant = stack.pop_back()
		budget+=1
		if budget>100000:
			return fail("complex model declaration.")
		if v is Dictionary:
			if v.has("uri") or (v.has("extensions") and (not v.extensions is Dictionary or not v.extensions.is_empty())):
				return fail("external resources and extensions are not supported.")
			for child in v.values():
				if child is Array or child is Dictionary:
					stack.append(child)
		elif v is Array:
			for child in v:
				if child is Array or child is Dictionary:
					stack.append(child)
	if j.meshes.size()>64 or j.nodes.size()>256 or j.scenes.size()!=1 or j.accessors.size()>2048 or j.bufferViews.size()>2048:
		return fail("model scene budget exceeded.")
	for pair in [["images",4],["textures",8],["materials",64],["cameras",0]]:
		var field: Variant = j.get(pair[0],[])
		if not field is Array or field.size()>pair[1]:
			return fail("unsupported or excessive "+str(pair[0])+".")
	for view in j.bufferViews:
		if int(view.get("byteOffset",0))+int(view.byteLength)>int(j.buffers[0].byteLength):
			return fail("buffer view outside declared buffer.")
	for accessor in j.accessors:
		if accessor.count>MAX_TRIANGLES*3:
			return fail("accessor exceeds model budget.")
	var pixels := 0
	for image in j.get("images",[]):
		var view: Dictionary = j.bufferViews[int(image.bufferView)]
		var size := reader.image_dimensions(data,bin_start+int(view.get("byteOffset",0)),int(view.byteLength),image.mimeType)
		if size.x>2048 or size.y>2048:
			return fail("textures must be at most 2048 × 2048.")
		pixels+=size.x*size.y
	# Reject invalid texture/material references before handing bytes to Godot.
	for texture in j.get("textures",[]):
		if not texture is Dictionary or not reader.integer(texture.get("source"),0,j.get("images",[]).size()-1):
			return fail("invalid texture source.")
	var counts: Array[int] = []
	var declared_triangles := 0
	var checked_positions := {}
	for mesh in j.meshes:
		if mesh.has("weights"):
			return fail("morph weights are not supported.")
		var faces := 0
		for primitive in mesh.primitives:
			if primitive.has("material") and not reader.integer(primitive.material,0,j.get("materials",[]).size()-1):
				return fail("invalid material reference.")
			var positions: Dictionary = j.accessors[int(primitive.attributes.POSITION)]
			var count := int(positions.count)
			var pv: Dictionary = j.bufferViews[int(positions.bufferView)]
			var start := bin_start+int(pv.get("byteOffset",0))+int(positions.get("byteOffset",0))
			var stride := int(pv.get("byteStride",12))
			if not checked_positions.has(int(primitive.attributes.POSITION)):
				checked_positions[int(primitive.attributes.POSITION)]=true
				for i in count:
					var p := start+i*stride
					var vertex := Vector3(data.decode_float(p),data.decode_float(p+4),data.decode_float(p+8))
					if not vertex.is_finite() or vertex.abs().length()>100000:
						return fail("invalid vertex coordinates.")
			if primitive.has("indices"):
				var a: Dictionary = j.accessors[int(primitive.indices)]
				var view: Dictionary = j.bufferViews[int(a.bufferView)]
				var size: int = {5121:1,5123:2,5125:4}[int(a.componentType)]
				var offset := bin_start+int(view.get("byteOffset",0))+int(a.get("byteOffset",0))
				var step := int(view.get("byteStride",size))
				count=int(a.count)
				for i in count:
					var p := offset+i*step
					var index := int(data[p]) if size==1 else (data.decode_u16(p) if size==2 else data.decode_u32(p))
					if index>=int(positions.count):
						return fail("triangle index outside positions.")
			faces+=int(count/3)
			declared_triangles+=int(count/3)
			if declared_triangles>MAX_TRIANGLES or faces>MAX_TRIANGLES:
				return fail("model exceeds 50,000 triangles.")
		counts.append(faces)
	var triangles := 0
	var meshes := 0
	for n in j.nodes:
		if n.has("weights"):
			return fail("morph weights are not supported.")
		if n.has("mesh"):
			meshes+=1
			triangles+=counts[int(n.mesh)]
	if meshes>MAX_MESHES or triangles>MAX_TRIANGLES:
		return fail("model exceeds triangle or instance budget.")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode=GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	state.create_animations=false
	if doc.append_from_buffer(data,"",state)!=OK:
		return fail("Godot could not decode model.")
	var source := doc.generate_scene(state)
	if source==null:
		return fail("Godot could not generate model scene.")
	var records: Array[Dictionary] = []
	collect(source,Transform3D.IDENTITY,records)
	source.free()
	if records.is_empty() or records.size()>MAX_MESHES:
		return fail("no supported model meshes.")
	var bounds := AABB()
	var actual := 0
	var first := true
	for r in records:
		var t: Transform3D = r.transform
		var mesh: Mesh = r.mesh
		if not t.is_finite() or t.basis.determinant()<=0 or mesh.get_surface_count()==0:
			return fail("unsupported mesh transform or empty surface.")
		var faces := mesh.get_faces()
		actual+=int(faces.size()/3)
		if faces.is_empty() or actual>MAX_TRIANGLES:
			return fail("invalid decoded triangles.")
		for v in faces:
			if not v.is_finite() or not (t*v).is_finite():
				return fail("invalid decoded vertices.")
		var aabb := t*mesh.get_aabb()
		if not aabb.position.is_finite() or not aabb.size.is_finite():
			return fail("invalid model bounds.")
		bounds=aabb if first else bounds.merge(aabb)
		first=false
	if bounds.size.x<.01 or bounds.size.z<.01 or bounds.size.x>100 or bounds.size.z>100 or bounds.size.y>100:
		return fail("model footprint must be 0.01–100 m; height at most 100 m.")
	var anchor := Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	for r in records:
		var t: Transform3D = r.transform
		t.origin-=anchor
		r.transform=t
	return {"records":records,"footprint":Vector2(bounds.size.x,bounds.size.z),"triangles":actual,"meshes":records.size(),"pixels":pixels}

func collect(n: Node, parent: Transform3D, records: Array[Dictionary]) -> void:
	var t := parent
	if n is Node3D:
		t=parent*n.transform
	if n is MeshInstance3D and n.mesh!=null:
		records.append({"mesh":n.mesh,"transform":t,"override":n.material_override,"name":str(n.name)})
	for child in n.get_children():
		collect(child,t,records)

static func populate(builder: RefCounted, parent: Node3D, template: Dictionary, scale: float) -> void:
	populate_transform(builder,parent,template,Transform3D(Basis.from_scale(Vector3.ONE*scale),Vector3.ZERO))

static func populate_transform(builder: RefCounted, parent: Node3D, template: Dictionary, fit: Transform3D) -> void:
	for r in template.records:
		var mesh: Mesh = r.mesh
		var t: Transform3D = fit*r.transform
		var instance := MeshInstance3D.new()
		instance.mesh=mesh
		instance.material_override=r.override
		instance.transform=t
		builder.attach(parent,instance,str(r.name))
		var faces := mesh.get_faces()
		for i in faces.size():
			faces[i]=t.basis*faces[i]
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision=true
		var body := StaticBody3D.new()
		body.position=t.origin
		builder.attach(parent,body,"Body")
		var collision := CollisionShape3D.new()
		collision.shape=shape
		builder.attach(body,collision,"Collision")
