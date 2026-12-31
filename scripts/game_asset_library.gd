extends RefCounted
## Game-owned, trusted catalog. Studio never supplies these IDs or resource paths.
## Static models are converted to embeddable resources before world construction;
## actors are decoded from self-contained GLB data, not editor dependencies.
const Catalog = preload("res://hannes_assets/catalog.gd")
const VegetationConfig = preload("res://scripts/vegetation_config.gd")
const CustomModel = preload("res://scripts/custom_model.gd")
const MAX_LIBRARY_TRIANGLES := 500000
const MAX_LIBRARY_MESHES := 2048
const MAX_ACTORS := 32
const DEFAULT := "crate"
const PROFILE_DEFAULT := "original"
const PROFILE_STYLIZED := "stylized"
const RenderConfig = preload("res://scripts/vegetation_render_config.gd")
const VegetationBatch = preload("res://scripts/vegetation_batch.gd")
var catalog := Catalog.new()
var packs := preload("res://scripts/asset_packs.gd").new(catalog)
var templates: Dictionary = {}
var texture_cache: Dictionary = {}
var material_cache: Dictionary = {}
var error := ""

func copy_texture(texture: Texture2D) -> Texture2D:
	if texture==null: return null
	var key := texture.get_instance_id()
	if texture_cache.has(key): return texture_cache[key]
	var image := texture.get_image()
	if image==null or image.is_empty(): return null
	if image.is_compressed() and image.decompress()!=OK: return null
	var result := ImageTexture.create_from_image(image)
	texture_cache[key]=result
	# Keep source resources alive alongside the detached cache, so instance IDs
	# cannot be recycled after a preview scene is released.
	texture_cache["source_%s"%key]=texture
	return result

func copy_material(source: Material) -> Material:
	if source==null: return null
	var key := source.get_instance_id()
	if material_cache.has(key): return material_cache[key]
	if not source is StandardMaterial3D: return null
	var result := source.duplicate() as StandardMaterial3D
	for i in BaseMaterial3D.TEXTURE_MAX:
		var texture: Texture2D = source.get_texture(i)
		if texture!=null:
			var detached := copy_texture(texture)
			if detached==null: return null
			result.set_texture(i,detached)
	material_cache[key]=result
	material_cache["source_%s"%key]=source
	return result

func prepare(id: String, pack: String="default") -> Dictionary:
	var design:=packs.design(pack)
	var key:=id+"@"+design if id.begins_with("characters.") else id
	if templates.has(key): return templates[key]
	var row := catalog.entry(id)
	if row.is_empty(): return {}
	var instance := catalog.instantiate(id)
	if instance==null: return {}
	var bounds := Catalog.mesh_bounds(instance)
	var result := {"id":id,"name":row.name,"footprint":Vector2(bounds.size.x,bounds.size.z),"bounds":bounds,
		"hint":row.collision_hint,"role":row.role,"triangles":0,"meshes":0,"records":[]}
	if row.role=="actor":
		# The Godot editor's imported skin references cannot be exported to an
		# isolated project. The bundled original GLB contains only data.
		if design not in packs.DESIGNS:
			instance.free()
			return {}
		var prefix:="" if design=="ember-vale" else design+"-"
		var path:="res://hannes_assets/runtime/"+prefix+("Ranger.bin" if id=="characters.zombie_smooth" else "Wanderer.bin")
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		state.handle_binary_image_mode=GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
		if doc.append_from_buffer(FileAccess.get_file_as_bytes(path),"",state)!=OK:
			instance.free()
			return {}
		var actor := doc.generate_scene(state) as Node3D
		if actor==null:
			instance.free()
			return {}
		var raw: Array = row.idle_bounds
		var b := AABB(Vector3(raw[0],raw[1],raw[2]),Vector3(raw[3],raw[4],raw[5]))
		var factor := float(row.target_size_m)/b.size.y
		var wrapper := Node3D.new()
		wrapper.add_child(actor)
		actor.scale*=factor
		actor.position=actor.position*factor-Vector3(b.get_center().x,b.position.y,b.get_center().z)*factor
		own_descendants(wrapper,wrapper)
		var player := Catalog.animation_player(wrapper)
		if player==null or not player.has_animation("ZombieIdle"):
			wrapper.free()
			instance.free()
			return {}
		player.autoplay="ZombieIdle"
		player.get_animation("ZombieIdle").loop_mode=Animation.LOOP_LINEAR
		var packed := PackedScene.new()
		if packed.pack(wrapper)!=OK:
			wrapper.free()
			instance.free()
			return {}
		result["actor"]=packed
		var body_mesh:MeshInstance3D=actor.find_children("*","MeshInstance3D",true,false)[0]
		result["triangles"]=int(body_mesh.mesh.get_faces().size()/3)
		result["design"]=design
		wrapper.free()
		result["meshes"]=1
	else:
		var records: Array[Dictionary] = []
		CustomModel.new().collect(instance,Transform3D.IDENTITY,records)
		for r in records:
			var src: Mesh = r.mesh
			var mesh := src.duplicate() as Mesh
			if mesh==null:
				instance.free()
				return {}
			mesh.resource_path=""
			for i in src.get_surface_count():
				var material := src.surface_get_material(i)
				if material!=null:
					var detached := copy_material(material)
					if detached==null:
						instance.free()
						return {}
					mesh.surface_set_material(i,detached)
			var override: Material = r.override
			var detached_override := copy_material(override)
			if override!=null and detached_override==null:
				instance.free()
				return {}
			result.records.append({"mesh":mesh,"transform":r.transform,"override":detached_override,"name":r.name})
			result.triangles+=int(src.get_faces().size()/3)
		result.meshes=records.size()
	instance.free()
	if result.meshes==0 or result.triangles<=0:
		return {}
	templates[key]=result
	return result

static func own_descendants(root: Node, owner_node: Node) -> void:
	for child in root.get_children():
		child.owner=owner_node
		own_descendants(child,owner_node)

func vegetation_ids(category:String,pack:String)->Array:
	var ids:Array=packs.pool(category,pack).duplicate()
	if ids.is_empty():
		for row in catalog.entries():
			if row.category==category and row.id.begins_with("nature.") and row.role!="actor": ids.append(row.id)
	return ids

func prepare_world(source: Dictionary, choices: Dictionary, profile := PROFILE_DEFAULT, transforms := {}, vegetation_mix := {}, render_settings := {}, pack := "default", world_scale := 1.0, height_scale := 1.0) -> Dictionary:
	error=""
	if not packs.has_pack(pack):
		error="Unknown asset pack."
		return {}
	var data := source.duplicate(false)
	# Internal resources are never accepted from an incoming World ZIP.
	for key in ["game_vegetation_mix","game_vegetation_pools","game_vegetation_template","game_grass_settings","game_render_settings","game_world_scale","game_height_scale"]:
		data.erase(key)
	if VegetationConfig.validated(source,vegetation_mix)!=vegetation_mix:
		error="Invalid vegetation category recipe."
		return {}
	data["game_design"]=packs.design(pack)
	data["game_render_settings"]=RenderConfig.validated(render_settings)
	data["game_world_scale"]=world_scale
	data["game_height_scale"]=height_scale
	var assets: Array = []
	var triangles := 0
	var meshes := 0
	var actors := 0
	for i in source.get("assets",[]).size():
		var a: Dictionary = source.assets[i].duplicate()
		if a.get("neutral_anchor",false):
			var transform: Dictionary = transforms.get(str(i),{})
			if not transform.is_empty():
				a["rotation"]=transform.rotation
				a["scale"]=transform.scale
			var id: Variant = choices.get(str(i),DEFAULT)
			if not id is String:
				error="Invalid asset selection."
				return {}
			id=packs.anchor(id,pack)
			if id!=DEFAULT:
				var template := prepare(id,pack)
				if template.is_empty():
					error="Could not load catalog asset: "+id
					return {}
				triangles+=int(template.triangles)
				meshes+=int(template.meshes)
				actors+=1 if template.role=="actor" else 0
				if triangles>MAX_LIBRARY_TRIANGLES or meshes>MAX_LIBRARY_MESHES or actors>MAX_ACTORS:
					error="Asset placement budget exceeded. Reduce the number or complexity of models."
					return {}
				a["game_asset"]=template
				a["footprint"]=template.footprint
				a["id"]=id
		assets.append(a)
	data["assets"]=assets
	if profile!=PROFILE_DEFAULT and profile!=PROFILE_STYLIZED:
		error="Unknown vegetation profile."
		return {}
	var conifers: Array=packs.pool("Conifers",pack)
	if profile==PROFILE_STYLIZED or (not conifers.is_empty() and (source.has("vegetation") or source.has("vegetation_zones"))):
		if not source.has("vegetation") and not source.has("vegetation_zones"):
			error="This world contains no vegetation zones."
			return {}
		var pine := prepare("nature.pine_tree_5" if conifers.is_empty() else conifers[0])
		if pine.is_empty():
			error="Stylized pine model is unavailable."
			return {}
		data["game_vegetation_template"]=pine
	if not vegetation_mix.is_empty():
		var pools := {}
		for category in VegetationConfig.CATEGORIES:
			var enabled := false
			for recipe in vegetation_mix.values():
				if int(recipe.densities[category])>0: enabled=true
			if not enabled: continue
			var pool: Array[Dictionary] = []
			var ids:=vegetation_ids(category,pack)
			for id in ids:
				var model := prepare(id)
				if model.is_empty():
					error="Could not load vegetation model: "+id
					return {}
				pool.append(model)
			if pool.is_empty():
				error="Empty vegetation category: "+category
				return {}
			pools[category]=pool
		data["game_vegetation_mix"]=vegetation_mix.duplicate(true)
		data["game_vegetation_pools"]=pools
	return data

static func populate(builder: RefCounted,parent: Node3D,template: Dictionary,s: float) -> void:
	if template.role=="actor":
		var node: Node3D = template.actor.instantiate()
		node.scale=Vector3.ONE*s
		builder.attach(parent,node,"Character")
		own_descendants(node,builder.world)
	else:
		var fit := Transform3D(Basis.from_scale(Vector3.ONE*s),Vector3.ZERO)
		for r in template.records:
			var instance := MeshInstance3D.new()
			instance.mesh=r.mesh
			instance.material_override=r.override
			instance.transform=fit*r.transform
			builder.attach(parent,instance,str(r.name))
	# Intentionally conservative proxy colliders. Supplies/grass do not block
	# movement; character models are passive, not combat agents.
	var b: AABB = template.bounds
	var shape: Shape3D
	var origin := b.get_center()*s
	match template.hint:
		"trunk":
			var cylinder := CylinderShape3D.new()
			cylinder.radius=clampf(minf(b.size.x,b.size.z)*.065,.08,.35)*s
			cylinder.height=maxf(.2,b.size.y*.72)*s
			origin=Vector3(0,cylinder.height*.5,0)
			shape=cylinder
		"static":
			var box := BoxShape3D.new()
			box.size=b.size*s
			shape=box
		"character_capsule":
			var capsule := CapsuleShape3D.new()
			capsule.radius=.28*s
			capsule.height=1.8*s
			origin=Vector3(0,capsule.height*.5,0)
			shape=capsule
	if shape!=null:
		var body := StaticBody3D.new()
		builder.attach(parent,body,"Body")
		var collision := CollisionShape3D.new()
		collision.shape=shape
		collision.position=origin
		builder.attach(body,collision,"Collision")
	builder.world.set_meta("bundled_assets",true)


# Batch the shared, low-complexity pine model into ordinary editable meshes
# per sector. Preserve UVs, tangents, materials and normals for textured bark
# and cutout needles; no GPU-only MultiMesh buffer in standalone exports.
static func bake_mesh(template: Dictionary, trees: Array) -> ArrayMesh:
	var baked := ArrayMesh.new()
	for r in template.records:
		var mesh: Mesh = r.mesh
		var local: Transform3D = r.transform
		for surface in mesh.get_surface_count():
			var source := mesh.surface_get_arrays(surface)
			var sv: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
			var sn: PackedVector3Array = source[Mesh.ARRAY_NORMAL] if source[Mesh.ARRAY_NORMAL]!=null else PackedVector3Array()
			var st: PackedFloat32Array = source[Mesh.ARRAY_TANGENT] if source[Mesh.ARRAY_TANGENT]!=null else PackedFloat32Array()
			var su: PackedVector2Array = source[Mesh.ARRAY_TEX_UV] if source[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
			var su2: PackedVector2Array = source[Mesh.ARRAY_TEX_UV2] if source[Mesh.ARRAY_TEX_UV2]!=null else PackedVector2Array()
			var sc: PackedColorArray = source[Mesh.ARRAY_COLOR] if source[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
			var si: PackedInt32Array = source[Mesh.ARRAY_INDEX] if source[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var tangents := PackedFloat32Array()
			var uv := PackedVector2Array()
			var uv2 := PackedVector2Array()
			var colors := PackedColorArray()
			var indices := PackedInt32Array()
			for tree in trees:
				var fit := Transform3D(Basis(Vector3.UP,float(tree.yaw)).scaled(Vector3.ONE*float(tree.scale)),tree.position)
				var transform := fit*local
				var normal_basis := transform.basis.inverse().transposed()
				var first := verts.size()
				for i in sv.size():
					verts.append(transform*sv[i])
					if not sn.is_empty(): normals.append((normal_basis*sn[i]).normalized())
					if not st.is_empty():
						var tangent := (transform.basis*Vector3(st[i*4],st[i*4+1],st[i*4+2])).normalized()
						tangents.append(tangent.x)
						tangents.append(tangent.y)
						tangents.append(tangent.z)
						tangents.append(st[i*4+3])
					if not su.is_empty(): uv.append(su[i])
					if not su2.is_empty(): uv2.append(su2[i])
					if not sc.is_empty(): colors.append(sc[i])
				if si.is_empty():
					for i in sv.size(): indices.append(first+i)
				else:
					for index in si: indices.append(first+index)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX]=verts
			if not normals.is_empty(): arrays[Mesh.ARRAY_NORMAL]=normals
			if not tangents.is_empty(): arrays[Mesh.ARRAY_TANGENT]=tangents
			if not uv.is_empty(): arrays[Mesh.ARRAY_TEX_UV]=uv
			if not uv2.is_empty(): arrays[Mesh.ARRAY_TEX_UV2]=uv2
			if not colors.is_empty(): arrays[Mesh.ARRAY_COLOR]=colors
			arrays[Mesh.ARRAY_INDEX]=indices
			baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			baked.surface_set_material(baked.get_surface_count()-1,r.override if r.override!=null else mesh.surface_get_material(surface))
	return baked

static func forest_sector(builder: RefCounted, parent: Node3D, template: Dictionary, trees: Array, label := "StylizedPines") -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh=bake_mesh(template,trees)
	builder.attach(parent,model,label)
	builder.world.set_meta("bundled_assets",true)
	return model

# One immutable mesh per model, shared by every nonempty spatial batch.
static func instanced_sector(builder: RefCounted,parent: Node3D,template: Dictionary,placements: Array,label: String, shadows := true, bundled := true) -> MultiMeshInstance3D:
	if not template.has("instanced_mesh"):
		template.instanced_mesh=bake_mesh(template,[{"position":Vector3.ZERO,"yaw":0.0,"scale":1.0}])
	var visual := VegetationBatch.new()
	visual.source_mesh=template.instanced_mesh
	var bounds: AABB
	var first:=true
	for item in placements:
		var fit := Transform3D(Basis(Vector3.UP,float(item.yaw)).scaled(Vector3.ONE*float(item.scale)),item.position)
		var aabb: AABB=fit*visual.source_mesh.get_aabb()
		bounds=aabb if first else bounds.merge(aabb)
		first=false
	visual.batch_bounds=bounds.grow(.01)
	visual.set_meta("scatter_instances",placements)
	visual.set_meta("vegetation_batch",true)
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	builder.attach(parent,visual,label)
	if bundled: builder.world.set_meta("bundled_assets",true)
	return visual
