extends RefCounted
## Game-owned catalog. Stable IDs are the public interface; paths are internal.
## An instantiated model is for display/placement only: collision, interaction
## and gameplay are deliberately separate responsibilities.
const CATALOG_PATH := "res://hannes_assets/catalog.json"
var _entries: Array[Dictionary] = []
var _by_id: Dictionary = {}
var error := ""
var _external: Dictionary = {}

func _init() -> void:
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		error = "Catalog not found."
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or parsed.get("schema_version") != 1 or not parsed.get("assets") is Array:
		error = "Invalid catalog schema."
		return
	for entry in parsed.assets:
		if not entry is Dictionary or not entry.get("id") is String or _by_id.has(entry.id) or not entry.get("scene") is String or not entry.scene.begins_with("res://hannes_assets/models/"):
			error = "Invalid or duplicate catalog entry."
			_entries.clear()
			_by_id.clear()
			return
		_entries.append(entry)
		_by_id[entry.id]=entry

func entries() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for row in _entries:
		copy.append(row.duplicate(true))
	return copy

func entry(id: String) -> Dictionary:
	return _by_id.get(id,{}).duplicate(true)

func register_external(row: Dictionary, model: Dictionary) -> void:
	_entries.append(row)
	_by_id[row.id]=row
	_external[row.id]=model

func instantiate(id: String) -> Node3D:
	var row: Dictionary = _by_id.get(id,{})
	if row.is_empty():
		return null
	if _external.has(id):
		var wrapper:=Node3D.new()
		var model: Dictionary=_external[id]
		wrapper.set_meta("reference_bounds",model.bounds)
		for r in model.records:
			var instance:=MeshInstance3D.new()
			instance.mesh=r.mesh
			instance.material_override=r.override
			instance.transform=r.transform
			wrapper.add_child(instance)
			instance.owner=wrapper
		return wrapper
	var packed := ResourceLoader.load(row.scene,"PackedScene") as PackedScene
	if packed == null:
		return null
	var node := packed.instantiate() as Node3D
	if node == null:
		return null
	var wrapper := Node3D.new()
	wrapper.name = str(row.name).validate_node_name()
	wrapper.set_meta("asset_id",id)
	wrapper.add_child(node)
	node.owner=wrapper
	# All dimensions are measured from imported geometry, with pivot at ground
	# centre. Survival supplies have authored metre-scale target lengths;
	# nature retains its original scale, characters are 1.8 m in their initial idle pose.
	var nature: bool=row.id.begins_with("nature.")
	var bounds := mesh_bounds(wrapper,nature)
	if row.has("idle_bounds"):
		# The generator records neutral bounds before animating the skeleton.
		var a: Array = row.idle_bounds
		bounds=AABB(Vector3(a[0],a[1],a[2]),Vector3(a[3],a[4],a[5]))
	var longest := maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
	var denominator := bounds.size.y if row.size_axis=="height" else longest
	if denominator<=0.00001 or not bounds.size.is_finite():
		wrapper.free()
		return null
	var factor := float(row.target_size_m)/denominator if float(row.target_size_m)>0 else 1.0
	node.scale*=factor
	node.position=node.position*factor-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*factor
	if nature:
		var actual := bounds.size*factor
		wrapper.set_meta("reference_bounds",AABB(Vector3(-actual.x*.5,0,-actual.z*.5),actual))
	if row.has("idle_bounds"):
		var normalized := bounds.size*factor
		wrapper.set_meta("reference_bounds",AABB(Vector3(-normalized.x*.5,0,-normalized.z*.5),normalized))
		var player := animation_player(node)
		if player!=null and player.has_animation("ZombieIdle"):
			wrapper.ready.connect(func():
				player.play("ZombieIdle")
				player.advance(0.0),CONNECT_ONE_SHOT)
	return wrapper

static func mesh_bounds(root: Node3D,exact_vertices: bool=false) -> AABB:
	if root.has_meta("reference_bounds"):
		return root.get_meta("reference_bounds")
	var result := AABB()
	var found := false
	var todo: Array = [[root,Transform3D.IDENTITY]]
	while not todo.is_empty():
		var pair: Array = todo.pop_back()
		var node: Node = pair[0]
		var transform: Transform3D = pair[1]
		if node is Node3D and node != root:
			transform = transform*node.transform
		if node is MeshInstance3D and node.mesh != null:
			if exact_vertices:
				# A rotated local AABB contains empty corners. Transforming
				# that box overestimates the bottom (especially spherical
				# bushes); use actual surface vertices before grounding.
				for surface in node.mesh.get_surface_count():
					var vertices: PackedVector3Array=node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
					for vertex in vertices:
						var point:=transform*vertex
						result=result.expand(point) if found else AABB(point,Vector3.ZERO)
						found=true
			else:
				var box: AABB=transform*node.get_aabb()
				result=result.merge(box) if found else box
				found=true
		for child in node.get_children():
			todo.append([child,transform])
	return result

static func animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := animation_player(child)
		if found != null:
			return found
	return null

func copy_external_except(destination:RefCounted,pack_id:String)->void:
	for id in _external:
		if _by_id[id].pack!=pack_id:
			destination.register_external(_by_id[id],_external[id])
