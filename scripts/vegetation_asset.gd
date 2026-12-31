extends RefCounted
## Deterministic, static tree placement. Native meshes and collision shapes
## are packed into the actual played scene; no script is attached to assets.
const MAX_TREES := 1000
const SPACING := 7.0
const SECTOR_SIZE := 96.0
const CLEARANCE := 2.4
const SLOPE := 0.70020754 # tan(35 degrees)
const PlacementAsset = preload("res://scripts/placement_asset.gd")
const WaterAsset = preload("res://scripts/water_asset.gd")
const Config = preload("res://scripts/vegetation_config.gd")
const GameAssets = preload("res://scripts/game_asset_library.gd")
const Grounding = preload("res://scripts/vegetation_grounding.gd")
const Layout = preload("res://scripts/vegetation_layout.gd")

const RenderConfig = preload("res://scripts/vegetation_render_config.gd")

static func settings(spec: Dictionary) -> Dictionary:
	return spec.get("vegetation_zones",spec.get("vegetation",{}))

static func zones_for(spec: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for zone in settings(spec).get("zones",[]):
		var r: Array = zone.bounds
		result.append({"rect":Rect2(r[0],r[1],r[2]-r[0],r[3]-r[1]),"width":int(zone.width),"height":int(zone.height),"data":Marshalls.base64_to_raw(zone.weights)})
	return result

# Nearest raster sample keeps black (excluded) cells strictly excluded.
# Multiple masks represent a union, with the largest density at overlaps.
static func zone_weight(uv: Vector2,zone: Dictionary) -> float:
	var r: Rect2 = zone.rect
	if uv.x<r.position.x or uv.x>r.end.x or uv.y<r.position.y or uv.y>r.end.y: return 0.0
	var point := (uv-r.position)/r.size
	var x := clampi(roundi(point.x*(zone.width-1)),0,zone.width-1)
	var y := clampi(roundi(point.y*(zone.height-1)),0,zone.height-1)
	return float(zone.data[y*zone.width+x])/255.0

static func weight_at(uv: Vector2,zones: Array[Dictionary]) -> float:
	var weight := 0.0
	for zone in zones: weight=maxf(weight,zone_weight(uv,zone))
	return weight

# Original mask union, for legacy callers and checking the painted coverage.
static func zone_at(uv: Vector2,zones: Array[Dictionary],controlled: bool) -> Vector2:
	if not controlled: return Vector2(0,1)
	var result := Vector2(-1,0)
	for i in zones.size():
		var w := zone_weight(uv,zones[i])
		if w>result.y: result=Vector2(i,w)
	return result

# Independent categories share a single bounded grid per category, not one
# exclusive winner across all categories. In same-category overlaps the
# maximum effective density controls acceptance; a stable cell ticket selects
# a recipe in proportion to its effective density. This avoids stacking copies
# while allowing both zones' seeds and variations to contribute.
static func category_at(uv: Vector2,zones: Array[Dictionary],controlled: bool,mixes: Dictionary,category: String,ticket: float,grid_spacing: float=0.0) -> Vector2:
	if not controlled:
		var recipe: Dictionary=mixes.get("0",{})
		if recipe.is_empty(): return Vector2(-1,0)
		var density:=Config.effective_density(recipe,category,grid_spacing)
		return Vector2(0,density) if density>0 else Vector2(-1,0)
	var total:=0.0
	var maximum:=0.0
	var contributors: Array[Vector2]=[]
	for i in zones.size():
		var key:=str(i)
		if not mixes.has(key): continue
		var strength:=Config.effective_density(mixes[key],category,grid_spacing)*zone_weight(uv,zones[i])
		if strength<=0: continue
		total+=strength
		maximum=maxf(maximum,strength)
		contributors.append(Vector2(i,total))
	if contributors.is_empty(): return Vector2(-1,0)
	var threshold:=clampf(ticket,0.0,.999999999)*total
	for c in contributors:
		if threshold<c.y: return Vector2(c.x,maximum)
	return Vector2(contributors.back().x,maximum)

# Related categories use ONE cell grid. Choose exactly one category/zone
# combination by its weight, but accept at the maximum effective density.
static func family_at(uv: Vector2,zones: Array[Dictionary],controlled: bool,mixes: Dictionary,categories: Array,ticket: float,grid_spacing: float=0.0) -> Vector3:
	if categories.size()==1:
		var chosen:=category_at(uv,zones,controlled,mixes,categories[0],ticket,grid_spacing)
		return Vector3(chosen.x,chosen.y,0)
	var total:=0.0
	var maximum:=0.0
	var contributors: Array[Vector3]=[]
	for i in (zones.size() if controlled else 1):
		var recipe: Dictionary=mixes.get(str(i),{})
		if recipe.is_empty(): continue
		var weight:=zone_weight(uv,zones[i]) if controlled else 1.0
		if weight<=0: continue
		for c in categories.size():
			var strength:=weight*Config.effective_density(recipe,categories[c],grid_spacing)
			if strength<=0: continue
			total+=strength
			maximum=maxf(maximum,strength)
			contributors.append(Vector3(i,total,c))
	if contributors.is_empty(): return Vector3(-1,0,-1)
	var threshold:=clampf(ticket,0.0,.999999999)*total
	for choice in contributors:
		if threshold<choice.y: return Vector3(choice.x,maximum,choice.z)
	var last: Vector3=contributors.back()
	return Vector3(last.x,maximum,last.z)

# Legacy forests remain on unconfigured masks, even if a separate grass-only
# mask overlaps them. Explicit category Trees take precedence in overlapping
# coverage to avoid duplicate legacy and catalog trees.
static func legacy_weight_at(uv: Vector2,zones: Array[Dictionary],mixes: Dictionary) -> float:
	var weight:=0.0
	for i in zones.size():
		var w:=zone_weight(uv,zones[i])
		if w<=0: continue
		var key:=str(i)
		if not mixes.has(key):
			weight=maxf(weight,w)
		else:
			for category in Config.TREE_CATEGORIES:
				if int(mixes[key].densities[category])>0: return 0.0
	return weight

static func horizontal(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func metres(p: Array,size: Vector2) -> Vector2:
	return (Vector2(float(p[0]),float(p[1]))-Vector2(.5,.5))*size

# Build bounded, metre-space clearance lists once. The expanded rectangles
# provide a cheap early-out before exact segment and rotated-pad checks.
static func protections(spec: Dictionary,size: Vector2,low_cover: bool=false) -> Dictionary:
	var corridors: Array[Dictionary] = []
	for kind in [0,1]:
		var paths: Array=settings(spec).roads if kind==0 else spec.get("rivers",[])
		for road in paths:
			var radius := float(road.width)*.5+float(road.shoulder)+CLEARANCE
			if low_cover:
				# Rivers render a ribbon of width/2 + half the shoulder. Roads retain their actual travel width.
				radius=float(road.width)*.5+(float(road.shoulder)*.5 if kind==1 else 0.0)+.18
			for i in range(1,road.points.size()):
				var a := metres(road.points[i-1],size)
				var b := metres(road.points[i],size)
				# Preserve the full oblique road/river clearance at the world edge.
				var tangent := (b-a).normalized()
				if i==1:
					a-=tangent*WaterAsset.edge_extension(a,-tangent,radius,size)
				if i==road.points.size()-1:
					b+=tangent*WaterAsset.edge_extension(b,tangent,radius,size)
				corridors.append({"a":a,"b":b,"radius":radius,"bounds":Rect2(a,Vector2.ZERO).expand(b).grow(radius)})
	for bridge in spec.bridges:
		var a := metres(bridge.a,size)
		var b := metres(bridge.b,size)
		var radius := float(bridge.width)*.5+(.4 if low_cover else CLEARANCE)
		corridors.append({"a":a,"b":b,"radius":radius,"bounds":Rect2(a,Vector2.ZERO).expand(b).grow(radius)})
	var pads: Array[Dictionary] = []
	for b in spec.buildings:
		pads.append({"center":metres(b.center,size),"half":Vector2(float(b.width)*.5,float(b.depth)*.5)+Vector2.ONE*(.4 if low_cover else CLEARANCE),"angle":deg_to_rad(float(b.get("rotation",0)))})
	for a in spec.get("assets",[]):
		pads.append({"center":metres(a.center,size),"half":PlacementAsset.half_size(a)+Vector2.ONE*(.4 if low_cover else CLEARANCE),"angle":-deg_to_rad(float(a.rotation))})
	var wet: Array[Rect2] = []
	for lake in spec.get("water_bodies",[]):
		for r in lake.rects:
			wet.append(Rect2(metres([r[0],r[1]],size),Vector2(float(r[2])-float(r[0]),float(r[3])-float(r[1]))*size).grow(.18 if low_cover else CLEARANCE))
	return {"corridors":corridors,"pads":pads,"wet":wet}

static func blocked(p: Vector2,protected: Dictionary,spawn: Vector2) -> bool:
	if p.distance_squared_to(spawn)<25:
		return true
	for pad in protected.pads:
		# 2D +rotation matches Godot Y-axis +rotation used by the building
		# footprint's inverse transform (x,z convention is sign-reversed).
		var local: Vector2 = (p-pad.center).rotated(-float(pad.angle))
		if absf(local.x)<=pad.half.x and absf(local.y)<=pad.half.y:
			return true
	for corridor in protected.corridors:
		if corridor.bounds.has_point(p) and Geometry2D.get_closest_point_to_segment(p,corridor.a,corridor.b).distance_squared_to(p)<=float(corridor.radius)*float(corridor.radius):
			return true
	for rect in protected.wet:
		if rect.has_point(p):
			return true
	return false

static func ground(builder: RefCounted,p: Vector2,size: Vector2,water_level: float,low_cover: bool=false) -> float:
	var uv := p/size+Vector2(.5,.5)
	var y: float = builder.height_at(uv.x,uv.y)
	if not is_finite(y) or y<water_level+(.08 if low_cover else .6):
		return NAN
	# Support the trunk on the final terrain and reject unstable steep banks.
	var probe:=.20 if low_cover else .65
	var slope:=1.428148 if low_cover else SLOPE # 55° low cover, 35° trees
	for offset in [Vector2(probe,0),Vector2(-probe,0),Vector2(0,probe),Vector2(0,-probe)]:
		var q: Vector2 = uv+offset/size
		if q.x<0 or q.x>1 or q.y<0 or q.y>1:
			return NAN
		var h: float = builder.height_at(q.x,q.y)
		if not is_finite(h) or absf(h-y)>probe*slope or h<water_level+(.03 if low_cover else .3):
			return NAN
	return y

static func tapered(builder: RefCounted,height: float,base: float,tip: float,color: Color) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.height=height
	mesh.bottom_radius=base
	mesh.top_radius=tip
	mesh.radial_segments=7
	mesh.rings=1
	mesh.material=builder.material(color)
	return mesh

# Bake spatial batches into ordinary ArrayMeshes. This uses one draw per
# material/sector and preserves every rendered position in a PackedScene,
# including headless serialization where MultiMesh buffers are unavailable.
static func batch(builder: RefCounted,parent: Node3D,label: String,mesh: CylinderMesh,trees: Array,offset: float) -> void:
	var source := mesh.get_mesh_arrays()
	var template_verts: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var template_normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var template_indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for tree in trees:
		var scale_value: float = tree.scale
		var basis := Basis(Vector3.UP,float(tree.yaw))
		var origin: Vector3 = tree.position+Vector3.UP*offset*scale_value
		var first := verts.size()
		for v in template_verts:
			verts.append(origin+basis*v*scale_value)
		for n in template_normals:
			normals.append(basis*n)
		for index in template_indices:
			indices.append(first+index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var baked := ArrayMesh.new()
	baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	baked.surface_set_material(0,mesh.material)
	var instance := MeshInstance3D.new()
	instance.mesh=baked
	builder.attach(parent,instance,label)

static func expansion_for(builder:RefCounted)->float:
	var amount:Variant=builder.get("scale_factor")
	return maxf(1.0,float(amount)) if amount is float and is_finite(amount) else 1.0

static func active_rects(zones:Array[Dictionary],controlled:bool,mixes:Dictionary,categories:Array,legacy:=false)->Array[Rect2]:
	var result:Array[Rect2]=[]
	if not controlled:
		if (legacy and not mixes.has("0")) or (not legacy and mixes.has("0")):
			result.append(Rect2(0,0,1,1))
		return result
	for i in zones.size():
		var recipe:Dictionary=mixes.get(str(i),{})
		var active:=recipe.is_empty() if legacy else false
		if not legacy and not recipe.is_empty():
			for cat in categories:
				if int(recipe.densities[cat])>0: active=true
		if not active: continue
		var r:=Layout.painted_rect(zones[i])
		if r.has_area(): result.append(r)
	return result

static func maximum_density(mixes:Dictionary,categories:Array)->float:
	var result:=0.0
	for recipe in mixes.values():
		for cat in categories:
			result=maxf(result,float(recipe.densities[cat])*.01)
	return result

static func populate_legacy(builder: RefCounted,parent: Node3D,spec: Dictionary,spawn: Vector3,visual_only:=false) -> void:
	var size := Vector2(float(spec.terrain.size_x),float(spec.terrain.size_z))
	var protected := protections(spec,size)
	var rng := RandomNumberGenerator.new()
	rng.seed=int(settings(spec).seed)
	var mixes: Dictionary = spec.get("game_vegetation_mix",{})
	var controlled := spec.has("vegetation_zones")
	var zones: Array[Dictionary] = []
	if controlled:
		zones = zones_for(spec)
	var expansion:=expansion_for(builder)
	var cap:=floori(MAX_TREES*Layout.budget_scale(expansion))
	var spacing := maxf(SPACING,sqrt(size.x*size.y/float(cap)))
	var nx := maxi(0,int(floor(size.x/spacing)))
	var nz := maxi(0,int(floor(size.y/spacing)))
	var cells:=PackedInt32Array()
	var expanded:=expansion>1.0
	if expanded:
		var plan:=Layout.plan(size,SPACING,cap,active_rects(zones,controlled,mixes,[],true))
		nx=plan.nx
		nz=plan.nz
		cells=plan.cells
		parent.set_meta("legacy_grid_spacing",maxf(size.x/nx,size.y/nz))
		parent.set_meta("vegetation_budget_scale",Layout.budget_scale(expansion))
	var sectors := {}
	var stylized: Dictionary = spec.get("game_vegetation_template",{})
	var support:=Grounding.procedural_trunk() if stylized.is_empty() else Grounding.profile(stylized)
	var count := 0
	var water_level := float(spec.get("water_level",-INF))
	if nx>0 and nz>0:
		for visit in (cells.size() if expanded else nx*nz):
			var cell_index:=cells[visit] if expanded else visit
			var x:=cell_index%nx
			var z:=floori(float(cell_index)/nx)
			var p := Vector2((x+.5+rng.randf_range(-.22,.22))/nx-.5,(z+.5+rng.randf_range(-.22,.22))/nz-.5)*size
			var scale_value := rng.randf_range(.8,1.22)
			var yaw := rng.randf_range(0,TAU)
			if controlled:
				var chance := rng.randf()
				var uv:=p/size+Vector2(.5,.5)
				var weight := weight_at(uv,zones) if mixes.is_empty() else legacy_weight_at(uv,zones,mixes)
				if weight<=0 or chance>weight:
					continue
			if not controlled and mixes.has("0"): continue
			if absf(p.x)>size.x*.5-CLEARANCE or absf(p.y)>size.y*.5-CLEARANCE or blocked(p,protected,horizontal(spawn)):
				continue
			var y := ground(builder,p,size,water_level)
			if not is_finite(y):
				continue
			y=Grounding.fit(builder,p,size,y,scale_value,yaw,support,water_level)
			if not is_finite(y): continue
			var sector := Vector2i(floori((p.x+size.x*.5)/SECTOR_SIZE),floori((p.y+size.y*.5)/SECTOR_SIZE))
			if not sectors.has(sector):
				sectors[sector]=[]
			sectors[sector].append({"position":Vector3(p.x,y,p.y),"scale":scale_value,"yaw":yaw})
			count+=1
	parent.set_meta("tree_count",count)
	if count==0:
		return
	# Original low-poly conifers, no downloaded assets or runtime dependency.
	var trunk := tapered(builder,2.7,.19,.12,Color("#62452e"))
	var lower := tapered(builder,3.0,1.40,0,Color("#31583b"))
	var upper := tapered(builder,2.6,1.02,0,Color("#416f46"))
	if not stylized.is_empty(): parent.set_meta("vegetation_profile","stylized")
	var rendering: Dictionary=spec.get("game_render_settings",{})
	var instance_forest:=not rendering.is_empty() and RenderConfig.instanced(rendering,"Conifers")
	var forest_cells:={}
	var rects: Array[Rect2]=[]
	if instance_forest: rects=terrain_rectangles(builder,size)
	for sector in sectors:
		var trees: Array = sectors[sector]
		var chunk: Node3D = builder.group(parent,"Trees_%d_%d"%[sector.x,sector.y])
		if instance_forest:
			for tree in trees:
				var p:Vector3=tree.position
				var cell:=terrain_cell(Vector2(p.x,p.z),rects,int(rendering.divisions.Conifers))
				if not forest_cells.has(cell): forest_cells[cell]=[]
				forest_cells[cell].append(tree)
		elif stylized.is_empty():
			batch(builder,chunk,"Trunks",trunk,trees,1.35)
			batch(builder,chunk,"LowerCrowns",lower,trees,2.65)
			batch(builder,chunk,"UpperCrowns",upper,trees,3.95)
		else:
			GameAssets.forest_sector(builder,chunk,stylized,trees)
		if visual_only: continue
		var body := StaticBody3D.new()
		builder.attach(chunk,body,"TrunkCollisions")
		for i in trees.size():
			var tree: Dictionary = trees[i]
			var collider := CollisionShape3D.new()
			var shape := CylinderShape3D.new()
			shape.radius=.19*float(tree.scale)
			shape.height=2.7*float(tree.scale)
			collider.shape=shape
			collider.position=tree.position+Vector3.UP*shape.height*.5
			builder.attach(body,collider,"Trunk_%03d"%[i+1])
	if instance_forest:
		var template: Dictionary=stylized
		if template.is_empty():
			template={"records":[]}
			for part in [[trunk,1.35],[lower,2.65],[upper,3.95]]:
				template.records.append({"mesh":part[0],"transform":Transform3D(Basis.IDENTITY,Vector3.UP*float(part[1])),"override":part[0].material})
		var layer: Node3D=builder.group(parent,"LegacyForestMultiMesh")
		for cell in forest_cells:
			var chunk: Node3D=builder.group(layer,"Terrain_%03d_Conifers_%d_%d"%[cell.x,cell.y,cell.z])
			chunk.set_meta("terrain_vegetation_cell",cell)
			chunk.set_meta("scatter_category","Conifers")
			var batch_node:=GameAssets.instanced_sector(builder,chunk,template,forest_cells[cell],"Conifers",true,not stylized.is_empty())
			batch_node.set_meta("legacy_forest",true)


# Category recipes use independent, deterministic jittered grids. The worst
# model triangle count sets a safe per-category candidate limit BEFORE any ray
# queries or geometry construction. Each grid point belongs to one contributing recipe per category.
# Assign to an actual imported terrain rectangle, including uneven edge chunks.
# A point exactly on a shared edge goes to the first containing chunk.
static func terrain_cell(p: Vector2,rects: Array[Rect2],divisions: int) -> Vector3i:
	for i in rects.size():
		var rect:=rects[i]
		if rect.size.x<=0 or rect.size.y<=0: continue
		if not rect.grow(.001).has_point(p): continue
		var uv: Vector2=(p-rect.position)/rect.size
		return Vector3i(i,clampi(floori(uv.x*divisions),0,divisions-1),clampi(floori(uv.y*divisions),0,divisions-1))
	# Arbitrary imported mesh footprints can overlap or have tiny rounding gaps.
	# Keep every accepted placement in a conservative overflow batch.
	return Vector3i(-1,0,0)

static func terrain_rectangles(builder: RefCounted,size: Vector2) -> Array[Rect2]:
	var rects: Array[Rect2]=[]
	if builder.get("terrain_rects")!=null: rects.assign(builder.get("terrain_rects"))
	if rects.is_empty(): rects.append(Rect2(-size*.5,size))
	return rects

static func populate(builder: RefCounted,parent: Node3D,spec: Dictionary,spawn: Vector3,preview:RefCounted=null) -> void:
	populate_legacy(builder,parent,spec,spawn,preview!=null)
	# Only the editor preview yields. All gameplay and export builds remain synchronous.
	var deadline:=Time.get_ticks_usec()+6500 if preview!=null else 0
	var mixes: Dictionary = spec.get("game_vegetation_mix",{})
	if mixes.is_empty(): return
	var pools: Dictionary = spec.get("game_vegetation_pools",{})
	var controlled := spec.has("vegetation_zones")
	var zones := zones_for(spec)
	var size := Vector2(float(spec.terrain.size_x),float(spec.terrain.size_z))
	var protected := protections(spec,size)
	var low_protected := protections(spec,size,true)
	var water_level := float(spec.get("water_level",-INF))
	var sector_size := maxf(SECTOR_SIZE,maxf(size.x,size.y)/4.0)
	var render_settings: Dictionary = spec.get("game_render_settings",RenderConfig.validated({"mode":"baked"}))
	var terrain_rects:=terrain_rectangles(builder,size)
	var category_counts := {}
	var triangle_count := 0
	var total := 0
	for cat in Config.CATEGORIES: category_counts[cat]=0
	var families: Array=Config.FAMILIES.keys()
	var expansion:=expansion_for(builder)
	var expanded:=expansion>1.0
	var grid_stats:={}
	for c in families.size():
		var family: String=families[c]
		var categories: Array=Config.FAMILIES[family]
		var pool: Array=[]
		for cat in categories: pool.append_array(pools.get(cat,[]))
		if pool.is_empty(): continue
		var low_cover:=family=="Grass" or family=="Plants & flowers"
		var clearance:=.22 if low_cover else CLEARANCE
		var maximum := 1
		for model in pool: maximum=maxi(maximum,int(model.triangles))
		var limits: Array = Layout.limits(Config.LIMITS[family],expansion)
		var cap := mini(int(limits[1]),int(float(limits[2])/maximum))
		var target:=Config.family_spacing(mixes,categories)
		# Explicitly tighter non-grass requests can use more candidates than
		# the old worst-model grid. Reserve enough budget for the least-cost
		# model in every enabled category; select affordable variants per
		# cell, never exceeding the same total family triangle budget.
		var adaptive:=family!="Grass" and target<float(limits[0])-.00001
		if adaptive:
			var required:=1
			for cat in categories:
				if not pools.has(cat): continue
				var min_cost:=2147483647
				for model in pools[cat]: min_cost=mini(min_cost,int(model.triangles))
				required=maxi(required,min_cost)
			cap=mini(int(limits[1]),int(float(limits[2])/required))
		var low_grass: Array=[]
		var heavy_grass: Dictionary={}
		# Grass is unusually sparse at R19's worst-model cap because one
		# of the three variants has many more polygons than the others.
		# Reserve one randomly chosen heavy slot per twenty candidates;
		# all other slots draw from the cheaper original models.
		# Calculate the exact worst-case cost BEFORE building any geometry.
		if family=="Grass" and pool.size()>=2:
			low_grass=pool.duplicate()
			low_grass.sort_custom(func(a,b):
				if int(a.triangles)==int(b.triangles): return str(a.id)<str(b.id)
				return int(a.triangles)<int(b.triangles))
			heavy_grass=low_grass.pop_back()
			var cheap_cost:=int(low_grass.back().triangles)
			var heavy_cost:=int(heavy_grass.triangles)
			cap=mini(int(limits[1]),int(float(limits[2])/(cheap_cost+(heavy_cost-cheap_cost)/20.0)))
			while cap>0 and ceili(cap/20.0)*heavy_cost+(cap-ceili(cap/20.0))*cheap_cost>int(limits[2]):
				cap-=1
		if cap<1: continue
		var category_sector:=maxf(24.0,maxf(size.x,size.y)/16.0) if family=="Grass" else sector_size
		var spacing := maxf(target,sqrt(size.x*size.y/float(cap)))
		var nx := clampi(int(floor(size.x/spacing)),1,cap)
		var nz := clampi(int(floor(size.y/spacing)),1,maxi(1,int(float(cap)/nx)))
		var cells:=PackedInt32Array()
		var density:=maximum_density(mixes,categories)
		if expanded:
			var plan:=Layout.plan(size,target,Layout.candidate_budget(cap,density),active_rects(zones,controlled,mixes,categories))
			nx=plan.nx
			nz=plan.nz
			cells=plan.cells
			spacing=plan.spacing
		var visits:=cells.size() if expanded else nx*nz
		var cell := size/Vector2(nx,nz)
		var layout_rng := RandomNumberGenerator.new()
		layout_rng.seed=int(settings(spec).seed)+7919*(c+1)
		var rng := RandomNumberGenerator.new()
		var groups := {}
		var family_used:=0
		var family_placed:=0
		var budget_rejected:=false
		var shuffle:=adaptive or (expanded and visits>cap)
		var cell_order: Array[int]=[]
		if shuffle:
			cell_order.assign(range(visits))
			var order_rng:=RandomNumberGenerator.new()
			order_rng.seed=int(settings(spec).seed)+15485863*(c+1)
			for i in range(cell_order.size()-1,0,-1):
				var j:=order_rng.randi_range(0,i)
				var swap:=cell_order[i]
				cell_order[i]=cell_order[j]
				cell_order[j]=swap
		for visit in visits:
			if preview!=null and visit%64==0 and Time.get_ticks_usec()>=deadline:
				preview.report(family,visit,visits)
				var before_yield:=Time.get_ticks_usec()
				await preview.tree.process_frame
				if preview.cancelled: return
				# Slow rendering should not starve the preview. Limit each
				# slice to half the wait between frames, with a hard ceiling.
				var now:=Time.get_ticks_usec()
				deadline=now+clampi((now-before_yield)>>1,6500,60000)
			if expanded and family_placed>=cap: break
			var ordinal:=cell_order[visit] if shuffle else visit
			var cell_index:=cells[ordinal] if expanded else ordinal
			var x:=cell_index%nx
			var z:=floori(float(cell_index)/nx)
			var p := (Vector2(x+.5+layout_rng.randf_range(-.19,.19),z+.5+layout_rng.randf_range(-.19,.19))/Vector2(nx,nz)-Vector2(.5,.5))*size
			# Stable ticket independent of layout and recipe RNG, so existing
			# disjoint masks retain exactly the same placements.
			var ticket:=float((int(settings(spec).seed)*1103515245+(c+1)*12345+(z*nx+x)*2654435761)&0x7fffffff)/2147483648.0
			var owner := family_at(p/size+Vector2(.5,.5),zones,controlled,mixes,categories,ticket,spacing)
			var key := str(int(owner.x))
			if owner.y<=0 or not mixes.has(key): continue
			var recipe: Dictionary = mixes[key]
			rng.seed=int(recipe.seed)*1000003+(c+1)*100003+(z*nx+x)*8191
			var jitter := Vector2(rng.randf_range(-.24,.24),rng.randf_range(-.24,.24))*cell
			var shifted := p+jitter
			var shifted_owner := family_at(shifted/size+Vector2(.5,.5),zones,controlled,mixes,categories,ticket,spacing)
			if shifted_owner.x==owner.x and shifted_owner.z==owner.z:
				p=shifted
				owner=shifted_owner
			if rng.randf()>=owner.y: continue
			if absf(p.x)>size.x*.5-clearance or absf(p.y)>size.y*.5-clearance or blocked(p,low_protected if low_cover else protected,horizontal(spawn)): continue
			var y := ground(builder,p,size,water_level,low_cover)
			if not is_finite(y): continue
			var category: String=categories[int(owner.z)]
			var selected_pool: Array=pools[category]
			var model: Dictionary
			if not heavy_grass.is_empty():
				var block:=floori(cell_index/20.0)
				var heavy_slot:=int((int(settings(spec).seed)*1103515245+block*2654435761)&0x7fffffff)%20
				model=heavy_grass if cell_index%20==heavy_slot else low_grass[rng.randi_range(0,low_grass.size()-1)]
			elif adaptive:
				# Remaining slots reserve an equal triangle allowance.
				# Visiting shuffled cells avoids a directional model gradient.
				var remaining:=maxi(1,mini(cap-family_placed,ceili(float(visits-visit)*density))) if expanded else nx*nz-visit
				var allowance:=int(float(int(limits[2])-family_used)/float(remaining))
				var affordable:Array=[]
				for candidate in selected_pool:
					if int(candidate.triangles)<=allowance: affordable.append(candidate)
				if affordable.is_empty():
					budget_rejected=true
					continue
				model=affordable[rng.randi_range(0,affordable.size()-1)]
			else:
				model=selected_pool[rng.randi_range(0,selected_pool.size()-1)]
			if expanded and family_used+int(model.triangles)>int(limits[2]):
				budget_rejected=true
				continue
			var variation := float(recipe.variation)*.01
			var scale_value := rng.randf_range(1.0-variation,1.0+variation)
			var yaw := rng.randf_range(0,TAU) if recipe.random_rotation else 0.0
			y=Grounding.fit(builder,p,size,y,scale_value,yaw,Grounding.profile(model),water_level,low_cover)
			if not is_finite(y): continue
			var sector: Variant = Vector2i(floori((p.x+size.x*.5)/category_sector),floori((p.y+size.y*.5)/category_sector))
			if RenderConfig.instanced(render_settings,category):
				var tile:=terrain_cell(p,terrain_rects,int(render_settings.divisions[category]))
				sector=Vector4i(tile.x,tile.y,tile.z,Config.CATEGORIES.find(category))
			if not groups.has(sector): groups[sector]={}
			if not groups[sector].has(model.id): groups[sector][model.id]={"model":model,"category":category,"placements":[]}
			groups[sector][model.id].placements.append({"position":Vector3(p.x,y,p.y),"scale":scale_value,"yaw":yaw,"zone":int(owner.x)})
			category_counts[category]+=1
			triangle_count+=int(model.triangles)
			family_used+=int(model.triangles)
			family_placed+=1
			total+=1
		if expanded:
			grid_stats[family]={"target":target,"grid":maxf(cell.x,cell.y),"limited":spacing>target+.001 or family_placed>=cap or family_used>=int(limits[2]) or budget_rejected,"candidates":visits,"candidate_budget":Layout.candidate_budget(cap,density),"placements":family_placed,"cap":cap,"triangles":family_used,"triangle_limit":int(limits[2])}
		if groups.is_empty(): continue
		var layer: Node3D = builder.group(parent,family.replace("&","and"))
		var collision_bodies:={}
		var collidable:=preview==null and (family=="Trees" or family=="Rocks")
		for sector in groups:
			var use_instances:=sector is Vector4i
			var chunk_name: String = "Terrain_%03d_%s_%d_%d"%[sector.x,Config.CATEGORIES[sector.w],sector.y,sector.z] if use_instances else "Sector_%d_%d"%[sector.x,sector.y]
			var chunk: Node3D = builder.group(layer,chunk_name)
			if use_instances:
				chunk.set_meta("terrain_vegetation_cell",Vector3i(sector.x,sector.y,sector.z))
				chunk.set_meta("scatter_category",Config.CATEGORIES[sector.w])
			var body: StaticBody3D
			if collidable and not use_instances:
				body=StaticBody3D.new()
				builder.attach(chunk,body,"Collisions")
			for id in groups[sector]:
				var group: Dictionary = groups[sector][id]
				var model: Dictionary = group.model
				var placements: Array = group.placements
				var visual: GeometryInstance3D = GameAssets.instanced_sector(builder,chunk,model,placements,model.name.validate_node_name(),family!="Grass") if use_instances else GameAssets.forest_sector(builder,chunk,model,placements,model.name.validate_node_name())
				if family=="Grass": visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				visual.set_meta("asset_id",id)
				visual.set_meta("scatter_category",group.category)
				visual.set_meta("scatter_instances",placements)
				if not collidable: continue
				var b: AABB = model.bounds
				for item in placements:
					if use_instances:
						# Keep physics grouping on the original R21 grid; render
						# subdivision never changes collision bodies or shapes.
						var p: Vector3=item.position
						var physics_cell:=Vector2i(floori((p.x+size.x*.5)/category_sector),floori((p.z+size.y*.5)/category_sector))
						if not collision_bodies.has(physics_cell):
							var physics_chunk: Node3D=builder.group(layer,"CollisionSector_%d_%d"%[physics_cell.x,physics_cell.y])
							var new_body:=StaticBody3D.new()
							builder.attach(physics_chunk,new_body,"Collisions")
							collision_bodies[physics_cell]=new_body
						body=collision_bodies[physics_cell]
					var collider := CollisionShape3D.new()
					var scale_value := float(item.scale)
					if family=="Trees":
						var cylinder := CylinderShape3D.new()
						cylinder.radius=clampf(minf(b.size.x,b.size.z)*.065,.08,.35)*scale_value
						cylinder.height=maxf(.2,b.size.y*.72)*scale_value
						collider.shape=cylinder
						collider.position=item.position+Vector3.UP*cylinder.height*.5
					else:
						var box := BoxShape3D.new()
						box.size=b.size*scale_value
						collider.shape=box
						collider.rotation.y=float(item.yaw)
						collider.position=item.position+Basis(Vector3.UP,float(item.yaw))*b.get_center()*scale_value
					builder.attach(body,collider,"Collider_%d"%[body.get_child_count()+1])
	parent.set_meta("scatter_category_counts",category_counts)
	if expanded:
		parent.set_meta("scatter_grid_stats",grid_stats)
		parent.set_meta("vegetation_budget_scale",Layout.budget_scale(expansion))
	parent.set_meta("scatter_count",total)
	var trees:=0
	for cat in Config.TREE_CATEGORIES: trees+=int(category_counts[cat])
	parent.set_meta("scatter_tree_count",trees)
	parent.set_meta("scatter_triangle_count",triangle_count)
	parent.set_meta("tree_count",int(parent.get_meta("tree_count",0))+trees)
