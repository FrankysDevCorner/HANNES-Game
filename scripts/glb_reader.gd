extends RefCounted
## R1 static, self-contained glTF 2.0 terrain subset. No external files or extensions.
const MAX_BYTES := 128 * 1024 * 1024
const MAX_TRIANGLES := 2_200_000
const MAX_MESHES := 256
const MAX_TERRAIN_IMAGES := MAX_MESHES * 3
const MAX_MODEL_IMAGES := 8
var error := ""

func fail(message: String) -> bool:
	error = message
	return false

func validate(data: PackedByteArray, terrain_textures:=false) -> bool:
	error = ""
	if data.size() < 28 or data.size() > MAX_BYTES or data.decode_u32(0) != 0x46546c67 or data.decode_u32(4) != 2 or data.decode_u32(8) != data.size():
		return fail("Invalid or oversized GLB 2.0 file.")
	var json_size := data.decode_u32(12)
	if json_size == 0 or json_size > 8*1024*1024 or json_size % 4 != 0 or 20+json_size+8 > data.size() or data.decode_u32(16) != 0x4e4f534a:
		return fail("Invalid GLB JSON chunk.")
	var bin_start := 28+json_size
	var bin_size := data.decode_u32(20+json_size)
	if data.decode_u32(24+json_size) != 0x004e4942 or bin_start+bin_size != data.size():
		return fail("GLB must contain one embedded binary chunk.")
	var j: Variant = JSON.parse_string(data.slice(20,20+json_size).get_string_from_utf8())
	if not j is Dictionary or not j.get("asset") is Dictionary or j.asset.get("version") != "2.0":
		return fail("Invalid glTF asset declaration.")
	for key in ["buffers","bufferViews","accessors","meshes","nodes","scenes"]:
		if not j.get(key) is Array or j[key].is_empty():
			return fail("Missing GLB "+key+".")
	if j.buffers.size() != 1 or not j.buffers[0] is Dictionary or j.buffers[0].has("uri") or not integer(j.buffers[0].get("byteLength"),1,bin_size):
		return fail("Only self-contained GLB files are supported.")
	if not j.get("extensionsUsed",[]) is Array or not j.get("extensionsRequired",[]) is Array or not j.get("extensionsUsed",[]).is_empty() or not j.get("extensionsRequired",[]).is_empty():
		return fail("GLB extensions are outside the R1 terrain subset.")
	if not j.get("animations",[]) is Array or not j.get("skins",[]) is Array or not j.get("animations",[]).is_empty() or not j.get("skins",[]).is_empty():
		return fail("Only static terrain meshes are supported.")
	if j.meshes.size() > MAX_MESHES or j.nodes.size() > 1024 or j.accessors.size() > 8192 or j.bufferViews.size() > 8192:
		return fail("GLB exceeds mesh or node budget.")
	for view in j.bufferViews:
		if not view is Dictionary or view.get("buffer") != 0 or not integer(view.get("byteOffset",0),0,bin_size) or not integer(view.get("byteLength"),1,bin_size) or int(view.get("byteOffset",0))+int(view.byteLength)>bin_size:
			return fail("Invalid embedded GLB buffer view.")
	for accessor in j.accessors:
		if not accessor is Dictionary or accessor.has("sparse") or not integer(accessor.get("bufferView"),0,j.bufferViews.size()-1) or not integer(accessor.get("count"),1,MAX_TRIANGLES*3):
			return fail("Invalid or unsupported GLB accessor.")
		var view: Dictionary = j.bufferViews[int(accessor.bufferView)]
		var component_sizes := {5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}
		var types := {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}
		if not integer(accessor.get("componentType"),5120,5126) or not component_sizes.has(int(accessor.componentType)) or not accessor.get("type") is String or not types.has(accessor.type):
			return fail("Unsupported GLB accessor encoding.")
		var element: int = component_sizes[int(accessor.componentType)]*types[accessor.type]
		var stride: Variant = view.get("byteStride",element)
		var offset: Variant = accessor.get("byteOffset",0)
		if not integer(stride,element,252) or not integer(offset,0,int(view.byteLength)) or int(offset)+(int(accessor.count)-1)*int(stride)+element > int(view.byteLength):
			return fail("GLB accessor exceeds its buffer view.")
	var images: Variant = j.get("images",[])
	if not images is Array or images.size()>(maxi(MAX_MODEL_IMAGES, mini(MAX_TERRAIN_IMAGES, j.meshes.size() * 3)) if terrain_textures else MAX_MODEL_IMAGES):
		return fail("GLB texture budget exceeded.")
	var pixels := 0
	for image in images:
		if not image is Dictionary or image.has("uri") or not integer(image.get("bufferView"),0,j.bufferViews.size()-1) or image.get("mimeType") not in ["image/png","image/jpeg"]:
			return fail("Only embedded PNG or JPEG textures are supported.")
		var view: Dictionary = j.bufferViews[int(image.bufferView)]
		var begin := bin_start+int(view.get("byteOffset",0))
		var length := int(view.byteLength)
		var size := image_dimensions(data,begin,length,str(image.mimeType))
		if size.x < 1 or size.y < 1 or size.x > 4096 or size.y > 4096:
			return fail("Embedded texture must be at most 4096×4096.")
		pixels += size.x*size.y
		if pixels > 64*1024*1024:
			return fail("GLB embedded texture pixel budget exceeded.")
	var mesh_triangles: Array[int] = []
	for mesh in j.meshes:
		if not mesh is Dictionary or not mesh.get("primitives") is Array or mesh.primitives.is_empty() or mesh.primitives.size()>16:
			return fail("Invalid GLB mesh.")
		var mesh_total := 0
		for primitive in mesh.primitives:
			if not primitive is Dictionary or primitive.get("mode",4)!=4 or primitive.has("targets") or not primitive.get("attributes") is Dictionary:
				return fail("Only static triangle primitives are supported.")
			var index: Variant = primitive.attributes.get("POSITION")
			if not integer(index,0,j.accessors.size()-1):
				return fail("GLB primitive has no valid positions.")
			var positions: Dictionary = j.accessors[int(index)]
			if positions.type!="VEC3" or positions.componentType!=5126:
				return fail("GLB positions must be Float32 VEC3.")
			for attribute in primitive.attributes.values():
				if not integer(attribute,0,j.accessors.size()-1) or j.accessors[int(attribute)].count != positions.count:
					return fail("GLB attribute count mismatch.")
			var count := int(positions.count)
			if primitive.has("indices"):
				if not integer(primitive.indices,0,j.accessors.size()-1):
					return fail("Invalid GLB index accessor.")
				var indices: Dictionary = j.accessors[int(primitive.indices)]
				if indices.type!="SCALAR" or int(indices.componentType) not in [5121,5123,5125]:
					return fail("Invalid GLB index type.")
				count = int(indices.count)
			if count%3!=0:
				return fail("Invalid GLB triangle count.")
			mesh_total += int(count/3)
		mesh_triangles.append(mesh_total)
	# Count instances, not just unique mesh definitions. Reject graph cycles/shared children.
	var parents := PackedInt32Array()
	parents.resize(j.nodes.size())
	for node in j.nodes:
		if not node is Dictionary or node.has("skin") or node.has("camera") or not node.get("children",[]) is Array:
			return fail("Unsupported GLB scene node.")
		for child in node.get("children",[]):
			if not integer(child,0,j.nodes.size()-1):
				return fail("Invalid GLB child node.")
			parents[int(child)] += 1
			if parents[int(child)]>1:
				return fail("GLB node has multiple parents.")
	var scene_index: Variant = j.get("scene",0)
	if not integer(scene_index,0,j.scenes.size()-1) or not j.scenes[int(scene_index)] is Dictionary or not j.scenes[int(scene_index)].get("nodes") is Array:
		return fail("Invalid GLB scene.")
	var todo: Array = j.scenes[int(scene_index)].nodes.duplicate()
	var visited := {}
	var triangle_count := 0
	var instances := 0
	while not todo.is_empty():
		var idx: Variant = todo.pop_back()
		if not integer(idx,0,j.nodes.size()-1) or visited.has(int(idx)):
			return fail("Invalid or cyclic GLB scene graph.")
		visited[int(idx)] = true
		var node: Dictionary = j.nodes[int(idx)]
		if node.has("mesh"):
			if not integer(node.mesh,0,j.meshes.size()-1):
				return fail("Invalid GLB mesh reference.")
			triangle_count += mesh_triangles[int(node.mesh)]
			instances += 1
			if triangle_count > MAX_TRIANGLES or instances > MAX_MESHES:
				return fail("GLB exceeds the 2.2M triangle / 256 mesh budget.")
		todo.append_array(node.get("children",[]))
	if instances==0 or visited.size()!=j.nodes.size():
		return fail("GLB must contain one connected set of static scene roots.")
	return true

func integer(v: Variant, lo: int, hi: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)==floorf(float(v)) and v>=lo and v<=hi

func be32(d: PackedByteArray, p: int) -> int:
	return (int(d[p])<<24)|(int(d[p+1])<<16)|(int(d[p+2])<<8)|int(d[p+3])

func image_dimensions(d: PackedByteArray,p: int,n: int,mime: String) -> Vector2i:
	if mime=="image/png":
		if n<33 or d.slice(p,p+8)!=PackedByteArray([137,80,78,71,13,10,26,10]):
			return Vector2i.ZERO
		return Vector2i(be32(d,p+16),be32(d,p+20))
	if n<4 or d[p]!=255 or d[p+1]!=216:
		return Vector2i.ZERO
	var end := p+n
	p+=2
	while p+4<=end:
		if d[p]!=255:
			break
		while p<end and d[p]==255:
			p+=1
		if p+2>=end:
			break
		var marker := int(d[p])
		p+=1
		if marker in [0xd8,0xd9,0xda]:
			break
		var length := (int(d[p])<<8)|int(d[p+1])
		if length<2 or p+length>end:
			break
		if marker in [0xc0,0xc1,0xc2] and length>=8:
			return Vector2i((int(d[p+5])<<8)|int(d[p+6]),(int(d[p+3])<<8)|int(d[p+4]))
		p+=length
	return Vector2i.ZERO
