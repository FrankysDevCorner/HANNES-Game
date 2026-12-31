extends SceneTree
# Independent standalone verifier has no Game code or catalog dependency.
const CATEGORIES=["Trees","Conifers","Dead trees","Palms","Grass","Rocks","Bushes","Flowering bushes","Plants","Flowers"]
const FAMILIES={"Trees":["Trees","Conifers","Dead trees","Palms"],"Grass":["Grass"],"Rocks":["Rocks"],"Bushes":["Bushes","Flowering bushes"],"Plants & flowers":["Plants","Flowers"]}
const INSTANCE_CAPS={"Trees":1000,"Grass":32000,"Rocks":450,"Bushes":650,"Plants & flowers":900}
const TRIANGLE_CAPS={"Trees":1300000,"Grass":4200000,"Rocks":250000,"Bushes":250000,"Plants & flowers":250000}

func family_of(category: String) -> String:
	for family in FAMILIES:
		if FAMILIES[family].has(category): return family
	return ""

func family_count(counts: Dictionary,family: String) -> int:
	var sum:=0
	for cat in FAMILIES[family]: sum+=int(counts.get(cat,0))
	return sum
var config_script: Script
var vegetation_script: Script
var errors: Array[String]=[]
var checks:=0

func _initialize() -> void: call_deferred("run")
func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:
		errors.append(label)
		push_error(label)

func layers(parent: Node3D) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D]=[]
	for layer in parent.get_children():
		for sector in layer.get_children():
			for visual in sector.get_children():
				if visual is MeshInstance3D and visual.has_meta("scatter_instances"): result.append(visual)
	return result

func fingerprint(vegetation: Node3D) -> String:
	var data: Array=[]
	for visual in layers(vegetation):
		data.append([str(visual.get_parent().get_parent().name)+"/"+str(visual.get_parent().name)+"/"+str(visual.name),visual.get_meta("asset_id"),visual.get_meta("scatter_instances")])
	return JSON.stringify(data)

func split_mask(data: Dictionary) -> void:
	var original: Dictionary=data.vegetation_zones.zones[0]
	var raw:=Marshalls.base64_to_raw(original.weights)
	var a:=raw.duplicate()
	var b:=raw.duplicate()
	for y in int(original.height):
		for x in int(original.width):
			var i:=y*int(original.width)+x
			if y<int(original.height)/2: b[i]=0
			else: a[i]=0
	var first:=original.duplicate(true)
	var second:=original.duplicate(true)
	first.weights=Marshalls.raw_to_base64(a)
	second.weights=Marshalls.raw_to_base64(b)
	data.vegetation_zones.zones=[first,second]

# forest_sector appends each instance's vertices contiguously to a surface.
# Verify true lowest transformed vertices, not a loose transformed AABB.
func actual_ground_contact(mesh: Mesh, placements: Array) -> bool:
	if placements.is_empty(): return false
	var bottoms:=PackedFloat32Array()
	bottoms.resize(placements.size())
	bottoms.fill(INF)
	for surface in mesh.get_surface_count():
		var vertices: PackedVector3Array=mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		if vertices.size()%placements.size()!=0: return false
		var stride:=int(vertices.size()/placements.size())
		for i in placements.size():
			for j in range(i*stride,(i+1)*stride):
				bottoms[i]=minf(bottoms[i],vertices[j].y)
	for i in placements.size():
		if not is_finite(bottoms[i]) or absf(bottoms[i]-float(placements[i].position.y))>.005: return false
	return true


func validate_scene(world: Node3D,standalone: bool=false) -> void:
	var veg:=world.get_node("Vegetation") as Node3D
	var counts: Dictionary=veg.get_meta("scatter_category_counts",{})
	check(counts.size()==10,"ten independent category counts")
	var triangles:=0
	var total:=0
	var seen: Dictionary={}
	var variants: Dictionary={}
	var points_ok:=true
	var meshes_ok:=true
	var collision_count:=0
	var grounded:=true
	var ground_checked:=0
	for layer in veg.get_children():
		for sector in layer.get_children():
			var body=sector.get_node_or_null("Collisions")
			if body!=null:
				collision_count+=body.get_child_count()
				for collider in body.get_children():
					meshes_ok=meshes_ok and collider is CollisionShape3D and collider.shape!=null
	for v in layers(veg):
		var category: String=v.get_meta("scatter_category")
		var id: String=v.get_meta("asset_id")
		var placements: Array=v.get_meta("scatter_instances")
		if not variants.has(category): variants[category]={}
		variants[category][id]=true
		total+=placements.size()
		if ["Bushes","Flowering bushes","Plants","Flowers"].has(category):
			grounded=grounded and actual_ground_contact(v.mesh,placements)
			ground_checked+=placements.size()
		meshes_ok=meshes_ok and v.owner==world and v.mesh is ArrayMesh
		var faces:=v.mesh.get_faces()
		triangles+=int(faces.size()/3)
		for surface in v.mesh.get_surface_count():
			var arrays:=v.mesh.surface_get_arrays(surface)
			meshes_ok=meshes_ok and arrays[Mesh.ARRAY_VERTEX]!=null and arrays[Mesh.ARRAY_COLOR]!=null and arrays[Mesh.ARRAY_COLOR].size()==arrays[Mesh.ARRAY_VERTEX].size() and v.mesh.surface_get_material(surface)!=null
		for record in placements:
			var p: Vector3=record.position
			var key:=family_of(category)+str(p)
			points_ok=points_ok and p.is_finite() and not seen.has(key)
			seen[key]=true
			var zone:=int(record.zone)
			points_ok=points_ok and (zone==0 or zone==1)
			if zone==1:
				points_ok=points_ok and category=="Grass" and is_equal_approx(float(record.scale),1.0) and is_zero_approx(float(record.yaw))
			else:
				points_ok=points_ok and float(record.scale)>=.75 and float(record.scale)<=1.25
	check(grounded and ground_checked>0,"baked bush/plant/flower vertices touch the ground in the actual scene")
	check(points_ok,"unique finite placements, independent zone categories and transforms")
	check(meshes_ok and triangles==int(veg.get_meta("scatter_triangle_count",0)),"editable batches with retained vertex colors/materials, exact triangle accounting")
	check(total==int(veg.get_meta("scatter_count",0)) and total>0,"scatter count matches actual geometry")
	check(collision_count==family_count(counts,"Trees")+int(counts.get("Rocks",0)),"only trees and rocks get collider proxies")
	for family in FAMILIES:
		check(family_count(counts,family)>0 and family_count(counts,family)<=int(INSTANCE_CAPS[family]),"populated and bounded "+family)
	check(variants.get("Grass",{}).size()==3,"all three grass variations used")
	check(variants.get("Trees",{}).size()>1,"random tree model diversity")
	check(triangles<=6250000,"bounded aggregate geometry")
	check(int(veg.get_meta("tree_count",0))==family_count(counts,"Trees"),"mixed zones replace the original trees")
	check(world.get_meta("bundled_assets",false),"model notice flag")
	print("MIX COUNTS ",counts," triangles ",triangles," batches ",layers(veg).size()," standalone ",standalone)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await process_frame
		validate_scene(world,true)
		print("VEGETATION MIX STANDALONE: ",errors.size()," errors / ",checks," checks")
		quit(0 if errors.is_empty() else 1);return
	if args.size()!=2: quit(1);return
	config_script=load("res://scripts/vegetation_config.gd")
	vegetation_script=load("res://scripts/vegetation_asset.gd")
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.asset_choices.path="user://r19-mix-test.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	var old_data:Dictionary=app.importer.read_bytes(bytes,"legacy.zip")
	app.asset_choices.write(app.asset_choices.key_for(old_data),{})
	check(await app.import_studio_world(bytes),"actual Studio mask import")
	if app.current_world==null: quit(1);return
	var source: Dictionary=app.source_world.duplicate(true)
	check(int(app.current_world.get_node("Vegetation").get_meta("tree_count"))==66 and app.vegetation_mix.is_empty(),"legacy default unchanged")
	# Overlap has a single deterministic owner, including at equal weight.
	var same: Array[Dictionary]=vegetation_script.zones_for(source)
	same.append(same[0].duplicate(true))
	check(vegetation_script.zone_at(Vector2(.1,.2),same,true)==Vector2(0,1),"equal mask weights use first zone")
	var gray: PackedByteArray=same[0].data.duplicate()
	gray.fill(127)
	same[0].data=gray
	check(vegetation_script.zone_at(Vector2(.1,.2),same,true)==Vector2(1,1),"strongest overlapping mask wins")
	var injected:=source.duplicate(true)
	injected["game_vegetation_mix"]={"0":{"seed":123}}
	injected["game_vegetation_pools"]={"Grass":["res://untrusted"]}
	injected["game_vegetation_template"]={"id":"untrusted"}
	injected["game_grass_settings"]={"mode":"instanced","divisions":999}
	injected["game_render_settings"]={"mode":"instanced","divisions":{}}
	var sanitized: Dictionary=app.importer.features(injected)
	check(not sanitized.is_empty() and not sanitized.has("game_vegetation_mix") and not sanitized.has("game_vegetation_pools") and not sanitized.has("game_vegetation_template") and not sanitized.has("game_grass_settings") and not sanitized.has("game_render_settings"),"importer strips internal Game-only declarations")
	split_mask(source)
	app.asset_choices.write(app.asset_choices.key_for(source),{})
	check(await app.accept_world(source),"two independently painted zones")
	app.open_asset_panel()
	await process_frame
	await process_frame
	var editor=app.asset_panel
	var panel=editor.vegetation_panel
	check(editor.vegetation_mode and panel.visible and panel.zone_picker.item_count==2,"vegetation editor automatically opens when no anchors")
	var before=app.snapshot
	panel.use_mix.button_pressed=true
	for category in CATEGORIES: panel.densities[category].value=100
	panel.spacings["Trees"].value=3.0
	panel.spacings["Dead trees"].value=11.0
	panel.zone_picker.select(1)
	panel.zone_picker.item_selected.emit(1)
	panel.use_mix.button_pressed=true
	for category in CATEGORIES:
		panel.category_checks[category].button_pressed=category=="Grass"
		if category=="Grass": panel.densities[category].value=100
	panel.spacings["Grass"].value=1.5
	check(editor.vegetation_mix["0"].spacing.Trees==3.0 and editor.vegetation_mix["0"].spacing["Dead trees"]==11.0 and is_equal_approx(float(editor.vegetation_mix["0"].spacing.Grass),.4) and editor.vegetation_mix["1"].spacing.Grass==1.5,"actual spacing inputs stage independent categories and zones")
	panel.select_zone(0)
	check(panel.spacings["Trees"].value==3.0 and panel.spacings["Dead trees"].value==11.0,"zone change restores staged spacing")
	panel.spacings["Trees"].value=7.0
	panel.spacings["Dead trees"].value=7.0
	panel.select_zone(1)
	panel.spacings["Grass"].value=.4
	panel.rotation_input.button_pressed=false
	panel.variation_input.value=0
	await process_frame
	await process_frame
	panel.placement_button.button_pressed=true
	await process_frame
	await process_frame
	panel.recipe_scroll.ensure_control_visible(panel.seed_input)
	await process_frame
	check(panel.recipe_scroll.get_global_rect().end.y<=editor.dock.get_global_rect().end.y and editor.dock.get_global_rect().end.y<=editor.get_viewport_rect().size.y and panel.seed_input.get_global_rect().end.y<=panel.recipe_scroll.get_global_rect().end.y+1,"scrolling editor fits 1280x720 and seed is reachable")
	panel.recipe_scroll.ensure_control_visible(panel.spacings["Grass"])
	await process_frame
	check(panel.spacings["Grass"].get_global_rect().end.x<=panel.recipe_scroll.get_global_rect().end.x+1 and panel.spacings["Grass"].get_global_rect().end.y<=panel.recipe_scroll.get_global_rect().end.y+1,"spacing controls fit and are reachable within inspector")
	var mix: Dictionary=editor.vegetation_mix.duplicate(true)
	check(mix.size()==2 and mix["0"].densities.Trees==100 and mix["1"].densities.Trees==0 and mix["0"].variation==25 and mix["1"].variation==0,"different zone recipes")
	check(app.vegetation_mix.is_empty() and app.snapshot==before,"no live geometry mutation")
	app.close_asset_panel()
	await process_frame
	check(app.vegetation_mix.is_empty() and app.snapshot==before,"cancel discards zone recipe")
	var invalid:=mix.duplicate(true)
	invalid["1"].densities.Grass=101
	check(not await app.apply_asset_choices({},"original",{},invalid),"invalid density rejected")
	invalid=mix.duplicate(true);invalid["99"]=invalid["0"].duplicate(true)
	check(not await app.apply_asset_choices({},"original",{},invalid),"unknown zone rejected")
	invalid=mix.duplicate(true);invalid["0"].densities["Weapons"]=50
	check(not await app.apply_asset_choices({},"original",{},invalid),"untrusted category rejected")
	invalid=mix.duplicate(true);invalid["0"].spacing.Grass=0.0
	check(not await app.apply_asset_choices({},"original",{},invalid),"zero spacing rejected")
	invalid=mix.duplicate(true);invalid["0"].spacing.Grass=INF
	check(not await app.apply_asset_choices({},"original",{},invalid),"non-finite spacing rejected")
	invalid=mix.duplicate(true);invalid["0"].spacing.Grass=50.1
	check(not await app.apply_asset_choices({},"original",{},invalid),"excessive spacing rejected")
	invalid=mix.duplicate(true);invalid["0"].spacing["Unknown"]=1.0
	check(not await app.apply_asset_choices({},"original",{},invalid),"unknown spacing category rejected")
	var start:=Time.get_ticks_msec()
	check(await app.apply_asset_choices({},"original",{},mix),"apply mixed zones")
	print("MIX build ms ",Time.get_ticks_msec()-start)
	if not app.current_world.get_node("Vegetation").has_meta("scatter_count"): quit(1);return
	validate_scene(app.current_world)
	var veg:=app.current_world.get_node("Vegetation") as Node3D
	var expected:=fingerprint(veg)
	var known_zones: Array[Dictionary]=vegetation_script.zones_for(source)
	var size:=Vector2(app.glb_builder.bounds.size.x,app.glb_builder.bounds.size.z)
	var protections: Dictionary=vegetation_script.protections(source,size)
	var low_protections: Dictionary=vegetation_script.protections(source,size,true)
	var spawn: Vector3=app.current_world.get_node("Player").position
	var safe:=true
	var Grounding=load("res://scripts/vegetation_grounding.gd")
	for v in layers(veg):
		var model:Dictionary=app.asset_library.prepare(v.get_meta("asset_id"))
		var support:Dictionary=Grounding.profile(model)
		for record in v.get_meta("scatter_instances"):
			var p: Vector3=record.position
			var xz:=Vector2(p.x,p.z)
			var uv:=xz/size+Vector2(.5,.5)
			var zone: Vector2=vegetation_script.zone_at(uv,known_zones,true)
			var low: bool=["Grass","Plants","Flowers"].has(v.get_meta("scatter_category"))
			var y: float=vegetation_script.ground(app.glb_builder,xz,size,float(source.get("water_level",-INF)),low)
			safe=safe and zone.y>0 and int(zone.x)==int(record.zone) and is_finite(y) and not vegetation_script.blocked(xz,low_protections if low else protections,Vector2(spawn.x,spawn.z))
			for point in support.points:
				var offset:=Basis(Vector3.UP,float(record.yaw))*Vector3(point)*float(record.scale)
				var q:=uv+Vector2(offset.x,offset.z)/size
				var h:float=app.glb_builder.height_at(q.x,q.y)
				safe=safe and is_finite(h) and p.y+offset.y<=h+.005
	check(safe,"all categories follow painted/erased mask, terrain slope, water, paths, pads and spawn")
	check(app.source_world==source and not app.source_world.has("game_vegetation_mix"),"incoming Studio data is unchanged")
	check(app.save_project(args[1]),"export applied scene")
	var clone: Node3D=app.snapshot.instantiate()
	check(fingerprint(clone.get_node("Vegetation"))==expected,"snapshot exact placement")
	clone.free()
	check(await app.accept_world(source),"reimport same world")
	check(app.vegetation_mix==mix and fingerprint(app.current_world.get_node("Vegetation"))==expected,"local recipes and deterministic generation")
	app.open_asset_panel()
	await process_frame
	check(app.asset_panel.vegetation_panel.use_mix.button_pressed,"saved recipe shown in editor")
	var changed:=mix.duplicate(true)
	changed["0"].seed+=1
	app.asset_panel.vegetation_panel.seed_input.value=changed["0"].seed
	app.asset_panel.apply_button.pressed.emit()
	var deadline:=Time.get_ticks_msec()+15000
	while is_instance_valid(app.asset_panel) and Time.get_ticks_msec()<deadline: await process_frame
	check(app.vegetation_mix==changed and not is_instance_valid(app.asset_panel),"actual Apply button commits new seed")
	check(fingerprint(app.current_world.get_node("Vegetation"))!=expected,"new seed changes distribution")
	# Untouched areas keep the default legacy forest.
	var partial:=mix.duplicate(true);partial.erase("1")
	check(await app.apply_asset_choices({},"original",{},partial),"mixed and legacy zones coexist")
	veg=app.current_world.get_node("Vegetation")
	check(int(veg.get_meta("tree_count",0))>int(veg.get_meta("scatter_tree_count",0)),"unconfigured zone still grows legacy trees")
	# Explicit zero densities clear the zone instead of falling back to trees.
	var empty:=mix.duplicate(true)
	for recipe in empty.values():
		for category in CATEGORIES: recipe.densities[category]=0
	check(await app.apply_asset_choices({},"original",{},empty),"all zero recipe is valid")
	veg=app.current_world.get_node("Vegetation")
	check(int(veg.get_meta("tree_count",0))==0 and int(veg.get_meta("scatter_count",0))==0,"all zero means no vegetation")
	# A legacy automatic declaration is one editable virtual zone.
	var automatic:=source.duplicate(true)
	automatic.vegetation={"seed":42,"roads":source.vegetation_zones.roads}
	automatic.erase("vegetation_zones")
	check(await app.accept_world(automatic),"automatic vegetation import")
	var only_grass: Dictionary=config_script.default_recipe(automatic,0)
	for category in CATEGORIES: only_grass.densities[category]=60 if category=="Grass" else 0
	check(await app.apply_asset_choices({},"original",{},{"0":only_grass}),"automatic world grass only")
	veg=app.current_world.get_node("Vegetation")
	check(int(veg.get_meta("tree_count",0))==0 and int(veg.get_meta("scatter_category_counts",{}).get("Grass",0))>0,"grass only contains no trees")
	# Anchors and vegetation coexist in the same editor without losing staged values.
	var joint:=source.duplicate(true)
	joint.assets=[{"id":"crate","neutral_anchor":true,"center":[.86,.13],"rotation":0.0,"scale":1.0}]
	app.asset_choices.write(app.asset_choices.key_for(joint),{})
	check(await app.accept_world(joint),"world with anchor and vegetation")
	app.open_asset_panel()
	await process_frame
	var joint_editor=app.asset_panel
	check(joint_editor.anchors.size()==1 and not joint_editor.vegetation_mode and joint_editor.vegetation_button.visible,"both editor modes available")
	joint_editor.select_anchor(0)
	joint_editor.search.text="battery big"
	joint_editor.refresh_catalog()
	joint_editor.select_asset(0)
	joint_editor.vegetation_button.pressed.emit()
	await process_frame
	joint_editor.vegetation_panel.use_mix.button_pressed=true
	check(joint_editor.vegetation_mode and joint_editor.vegetation_panel.visible and not joint_editor.markers[0].visible,"switch to vegetation mode")
	joint_editor.anchors_button.pressed.emit()
	await process_frame
	check(not joint_editor.vegetation_mode and joint_editor.choices.get("0")=="survival.battery_big" and joint_editor.vegetation_mix.has("0"),"both independent staged changes retained")
	app.close_asset_panel()
	await process_frame
	check(app.anchor_choices.is_empty() and app.vegetation_mix.is_empty(),"cancel clears stages in both modes")
	# A changed world signature uses default settings, and R18 prefs are readable.
	check(await app.import_studio_world(bytes),"original world reopens")
	check(app.vegetation_mix.is_empty() and int(app.current_world.get_node("Vegetation").get_meta("tree_count",0))==66,"independent world preferences")
	# Maximum density across full coverage must stay within the shared cap.
	var full: Dictionary=app.source_world.duplicate(true)
	var full_zone: Dictionary=full.vegetation_zones.zones[0]
	var white:=PackedByteArray()
	white.resize(int(full_zone.width)*int(full_zone.height))
	white.fill(255)
	full_zone.weights=Marshalls.raw_to_base64(white)
	check(await app.accept_world(full),"full coverage stress world")
	var dense: Dictionary=config_script.default_recipe(full,0)
	for category in CATEGORIES: dense.densities[category]=100
	start=Time.get_ticks_msec()
	check(await app.apply_asset_choices({},"original",{},{"0":dense}),"all categories at maximum density")
	veg=app.current_world.get_node("Vegetation")
	var stress: Dictionary=veg.get_meta("scatter_category_counts",{})
	var budgets: Dictionary={}
	for visual in layers(veg):
		var family:=family_of(visual.get_meta("scatter_category"))
		budgets[family]=int(budgets.get(family,0))+int(visual.mesh.get_faces().size()/3)
	var valid_budgets:=true
	for family in FAMILIES:
		valid_budgets=valid_budgets and family_count(stress,family)>0 and family_count(stress,family)<=INSTANCE_CAPS[family] and int(budgets.get(family,0))<=TRIANGLE_CAPS[family]
	check(valid_budgets,"maximum density respects every category's geometry/instance caps")
	print("MIX STRESS ",stress," triangles ",veg.get_meta("scatter_triangle_count",0)," batches ",layers(veg).size()," native build ms ",Time.get_ticks_msec()-start)
	# R20: all original nature assets mapped to exact subcategories.
	var expected_inventory={"Trees":15,"Conifers":5,"Dead trees":10,"Palms":5,"Grass":3,"Rocks":5,"Bushes":3,"Flowering bushes":3,"Plants":3,"Flowers":11}
	var actual_inventory: Dictionary={}
	for row in app.asset_library.catalog.entries():
		if row.id.begins_with("nature."): actual_inventory[row.category]=int(actual_inventory.get(row.category,0))+1
	check(actual_inventory==expected_inventory,"all 63 nature models in the correct fine categories")
	var correct_pool:=true
	var unique_trees: Dictionary={}
	for v in layers(veg):
		var id: String=v.get_meta("asset_id")
		var cat: String=v.get_meta("scatter_category")
		correct_pool=correct_pool and app.asset_library.catalog.entry(id).category==cat
		if family_of(cat)=="Trees":
			for item in v.get_meta("scatter_instances"):
				var pos: Vector3=item.position
				correct_pool=correct_pool and not unique_trees.has(pos)
				unique_trees[pos]=true
	check(correct_pool and unique_trees.size()==family_count(stress,"Trees"),"no wrong-model selection or stacking tree subcategories")
	var all_types:=true
	for cat in CATEGORIES: all_types=all_types and int(stress.get(cat,0))>0
	check(all_types,"all ten categories can generate simultaneously")
	# Near-edge low vegetation still respects the real path/water bounds.
	var full_size:=Vector2(app.glb_builder.bounds.size.x,app.glb_builder.bounds.size.z)
	var former: Dictionary=vegetation_script.protections(full,full_size)
	var current: Dictionary=vegetation_script.protections(full,full_size,true)
	var actual_spawn: Vector3=app.current_world.get_node("Player").position
	var sp:=Vector2(actual_spawn.x,actual_spawn.z)
	var road_segments: int=0
	for road in full.vegetation_zones.roads: road_segments+=road.points.size()-1
	var river_segments: int=0
	for river in full.rivers: river_segments+=river.points.size()-1
	var nearer_roads:=0
	var nearer_rivers:=0
	var nearer_lakes:=0
	var protected_ok:=true
	for v in layers(veg):
		if v.get_meta("scatter_category")!="Grass": continue
		for item in v.get_meta("scatter_instances"):
			var pos: Vector3=item.position
			var p:=Vector2(pos.x,pos.z)
			protected_ok=protected_ok and not vegetation_script.blocked(p,current,sp)
			var road_near:=false
			var river_near:=false
			for j in road_segments+river_segments:
				var corridor: Dictionary=former.corridors[j]
				if corridor.bounds.has_point(p) and Geometry2D.get_closest_point_to_segment(p,corridor.a,corridor.b).distance_to(p)<=corridor.radius:
					if j<road_segments: road_near=true
					else: river_near=true
			if road_near: nearer_roads+=1
			if river_near: nearer_rivers+=1
			for rect in former.wet:
				if rect.has_point(p):
					nearer_lakes+=1
					break
	check(protected_ok and nearer_roads>0 and nearer_rivers>0 and nearer_lakes>0,"grass populates former road/river/lake buffers but not protected footprints")
	print("R20 EDGE GRASS road ",nearer_roads," river ",nearer_rivers," lake ",nearer_lakes)
	# Saved old local configuration migrates only its trusted five keys.
	var old={"seed":4242,"variation":12,"random_rotation":false,"densities":{"Trees":72,"Grass":100,"Rocks":0,"Bushes":35,"Plants & flowers":20}}
	var key: String=app.asset_choices.key_for(full)
	check(app.asset_choices.write(key,{},"original",{},{"0":old}),"write old R19 local preference fixture")
	var migrated: Dictionary=app.asset_choices.read_vegetation(key,full)
	check(migrated.size()==1 and migrated["0"].seed==4242 and migrated["0"].variation==12 and not migrated["0"].random_rotation and migrated["0"].densities=={"Trees":72,"Conifers":72,"Dead trees":0,"Palms":0,"Grass":100,"Rocks":0,"Bushes":35,"Flowering bushes":35,"Plants":20,"Flowers":20},"old densities and seed preserved; special trees opt in")
	check(not await app.apply_asset_choices({},"original",{},{"0":old}),"old schema not accepted as live editor input")
	check(migrated["0"].spacing==config_script.DEFAULT_SPACING,"R19 migration fills default spacing")
	var old_r20: Dictionary=config_script.default_recipe(full,0)
	old_r20.densities["Dead trees"]=89
	old_r20.erase("spacing")
	check(app.asset_choices.write(key,{},"original",{},{"0":old_r20}),"write R20 ten-category local preference")
	var migrated_r20: Dictionary=app.asset_choices.read_vegetation(key,full)
	check(migrated_r20["0"].densities==old_r20.densities and migrated_r20["0"].spacing==config_script.DEFAULT_SPACING,"R20 local density and default spacing migrated")
	check(not await app.apply_asset_choices({},"original",{},{"0":old_r20}),"R20 incomplete live recipe rejected")
	# Original nature models all have exact bottoms, including rotated bush,
	# petal and plant models. Test actual prepared mesh vertices independently
	# of the metadata and of selected/visible variants.
	var nature_count:=0
	var max_gap:=0.0
	for row in app.asset_library.catalog.entries():
		if not row.id.begins_with("nature."): continue
		var prepared: Dictionary=app.asset_library.prepare(row.id)
		var lower:=INF
		for record in prepared.records:
			for surface in record.mesh.get_surface_count():
				for vertex in record.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					lower=minf(lower,(record.transform*vertex).y)
		max_gap=maxf(max_gap,absf(lower))
		nature_count+=1
	check(nature_count==63 and max_gap<.001,"all 63 original nature model bottoms normalized from true vertices")
	print("R21 maximum original-model ground gap ",max_gap," m")
	var horror: Dictionary=config_script.default_recipe(full,0)
	for cat in CATEGORIES: horror.densities[cat]=100 if cat=="Dead trees" else 0
	check(await app.apply_asset_choices({},"original",{},{"0":horror}),"dedicated dead-tree world recipe")
	veg=app.current_world.get_node("Vegetation")
	var horror_count:=0
	var horror_valid:=true
	for v in layers(veg):
		horror_valid=horror_valid and v.get_meta("scatter_category")=="Dead trees" and str(v.get_meta("asset_id")).begins_with("nature.dead_tree_")
		horror_count+=v.get_meta("scatter_instances").size()
	var horror_collision_count:=0
	for layer in veg.get_children():
		for sector in layer.get_children():
			var body=sector.get_node_or_null("Collisions")
			if body!=null: horror_collision_count+=body.get_child_count()
	check(horror_valid and horror_count>0 and horror_count==horror_collision_count and horror_count==int(veg.get_meta("tree_count",0)),"dead-tree-only world has only dead trees and trunk collisions")
	print("R20 HORROR ",horror_count," dead trees")

	# Different requested spacings at the same density. Grass belongs to its
	# own family, so changing only grass leaves other categories untouched.
	var custom:=horror.duplicate(true)
	custom.densities.Grass=100
	custom.spacing.Grass=1.5
	custom.spacing["Dead trees"]=4.0
	check(await app.apply_asset_choices({},"original",{},{"0":custom}),"apply custom metre spacing at unchanged 100 percent density")
	veg=app.current_world.get_node("Vegetation")
	var custom_counts: Dictionary=veg.get_meta("scatter_category_counts")
	var custom_trees:=int(custom_counts["Dead trees"])
	var custom_grass:=int(custom_counts.Grass)
	check(custom_trees>horror_count and custom_grass>100 and custom_grass<int(stress.Grass)/2,"smaller tree spacing produces more trees; larger grass spacing produces fewer grass placements")
	var tree_triangles:=0
	var grass_triangles:=0
	for v in layers(veg):
		if v.get_meta("scatter_category")=="Dead trees": tree_triangles+=int(v.mesh.get_faces().size()/3)
		elif v.get_meta("scatter_category")=="Grass": grass_triangles+=int(v.mesh.get_faces().size()/3)
	check(tree_triangles<=TRIANGLE_CAPS.Trees and grass_triangles<=TRIANGLE_CAPS.Grass and custom_trees<=INSTANCE_CAPS.Trees,"adaptive tighter spacing stays within existing family geometry budgets")
	print("R21 adaptive tree triangles ",tree_triangles," / ",TRIANGLE_CAPS.Trees)

	var only_grass_changed:=custom.duplicate(true)
	only_grass_changed.spacing.Grass=2.5
	check(await app.apply_asset_choices({},"original",{},{"0":only_grass_changed}),"independent grass spacing change")
	var reduced_counts: Dictionary=app.current_world.get_node("Vegetation").get_meta("scatter_category_counts")
	check(reduced_counts["Dead trees"]==custom_trees and reduced_counts.Grass<custom_grass,"grass spacing does not alter dead tree count")
	check(await app.accept_world(full),"reopen custom spacing world")
	check(app.vegetation_mix["0"].spacing==only_grass_changed.spacing and app.current_world.get_node("Vegetation").get_meta("scatter_category_counts")==reduced_counts,"custom spacing persists and deterministic placement restored")
	print("R21 spacing: dead trees 7m ",horror_count," / 4m ",custom_trees,"; grass default ",stress.Grass," / 1.5m ",custom_grass," / 2.5m ",reduced_counts.Grass)
	# Related types remain on one family grid; their spacing targets affect
	# the chosen recipe weight per occupied cell, not a duplicate grid.
	var related:=horror.duplicate(true)
	related.densities.Trees=100
	related.spacing.Trees=4.0
	related.spacing["Dead trees"]=8.0
	check(is_equal_approx(config_script.effective_density(related,"Dead trees",4.0),.25) and is_equal_approx(config_script.effective_density(related,"Trees",4.0),1.0),"shared-grid density weighting respects requested spacing")

	DirAccess.remove_absolute(app.asset_choices.path)
	print("VEGETATION MIX: ",errors.size()," errors / ",checks," checks")
	quit(0 if errors.is_empty() else 1)
