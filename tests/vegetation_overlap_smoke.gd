extends SceneTree
# Fixtures are real Studio R16 exports of two separately authored Nodes.
# The same verifier runs in a completely independent exported Godot project.
const CATEGORIES=["Trees","Conifers","Dead trees","Palms","Grass","Rocks","Bushes","Flowering bushes","Plants","Flowers"]
# Ember Vale uses cheaper tree meshes and new ground-contact profiles.
# Freeze separate and overlapping Studio fixtures independently.
const OVERLAP_TREES:=272
const OVERLAP_GRASS:=31375
var errors: Array[String]=[]
var checks:=0
func _initialize(): call_deferred("run")
func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:
		errors.append(label)
		push_error(label)

func records(veg: Node) -> Dictionary:
	var result: Dictionary={}
	for layer in veg.get_children():
		for sector in layer.get_children():
			for visual in sector.get_children():
				if visual is MeshInstance3D and visual.has_meta("scatter_instances"):
					var category: String=visual.get_meta("scatter_category")
					if not result.has(category): result[category]=[]
					result[category].append_array(visual.get_meta("scatter_instances"))
	return result

func fingerprint(veg: Node) -> String:
	return JSON.stringify(records(veg))

func validate_layers(world: Node3D) -> void:
	var veg:=world.get_node("Vegetation")
	var r:=records(veg)
	var counts: Dictionary=veg.get_meta("scatter_category_counts",{})
	check(r.has("Trees") and r.has("Grass") and r.size()==2,"both independent categories and no disabled ones")
	if not r.has("Trees") or not r.has("Grass"): return
	check(r.Trees.size()==int(counts.Trees) and r.Grass.size()==int(counts.Grass),"instance metadata matches category counts")
	check(r.Trees.size()>20 and r.Grass.size()>100,"both categories actually populate")
	var valid:=true
	for item in r.Trees: valid=valid and int(item.zone)==0
	for item in r.Grass: valid=valid and int(item.zone)==1
	check(valid,"each category uses its corresponding node")
	var triangles:=0
	var collisions:=0
	var meshes_ok:=true
	for layer in veg.get_children():
		for sector in layer.get_children():
			for node in sector.get_children():
				if node is MeshInstance3D:
					meshes_ok=meshes_ok and node.mesh is ArrayMesh and node.owner==world
					triangles+=int(node.mesh.get_faces().size()/3)
				if node is StaticBody3D: collisions+=node.get_child_count()
	check(meshes_ok and triangles==int(veg.get_meta("scatter_triangle_count",0)),"actual baked render geometry")
	check(collisions==r.Trees.size() and int(veg.get_meta("tree_count",0))==r.Trees.size(),"tree collision proxies; grass has no colliders")

func configure_recipe(panel: Control,index: int,category: String) -> void:
	# Small zone counts expose actual buttons, not a collapsed dropdown.
	if panel.zone_buttons.size()>index: panel.zone_buttons[index].pressed.emit()
	else:
		panel.zone_picker.select(index)
		panel.zone_picker.item_selected.emit(index)
	panel.use_mix.button_pressed=true
	for name in CATEGORIES:
		panel.category_checks[name].button_pressed=name==category
		if name==category: panel.densities[name].value=100

func recipe(config: Script,source: Dictionary,index: int,category: String) -> Dictionary:
	var r: Dictionary=config.default_recipe(source,index)
	for name in CATEGORIES: r.densities[name]=100 if name==category else 0
	return r

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await process_frame
		validate_layers(world)
		var r:=records(world.get_node("Vegetation"))
		check(r.get("Trees",[]).size()==OVERLAP_TREES and r.get("Grass",[]).size()==OVERLAP_GRASS,"both categories with denser grass in standalone scene")
		print("VEGETATION OVERLAP STANDALONE: ",errors.size()," errors / ",checks," checks")
		quit(0 if errors.is_empty() else 1);return
	if args.size()!=3: quit(1);return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.asset_choices.path="user://r191-overlap-test.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var config: Script=load("res://scripts/vegetation_config.gd")
	var scatter: Script=load("res://scripts/vegetation_asset.gd")
	var separated:=FileAccess.get_file_as_bytes(args[0])
	var overlap:=FileAccess.get_file_as_bytes(args[1])
	check(await app.import_studio_world(separated),"actual two-node disjoint Studio ZIP")
	if app.current_world==null: quit(1);return
	app.open_asset_panel()
	await process_frame
	var editor=app.asset_panel
	var panel=editor.vegetation_panel
	check(panel.zone_picker.item_count==2 and panel.zone_title.text.ends_with("2 zones") and panel.zone_tabs.visible and panel.zone_buttons.size()==2 and not panel.zone_picker.visible,"both exported nodes directly visible in UI")
	configure_recipe(panel,0,"Trees")
	configure_recipe(panel,1,"Grass")
	var mix: Dictionary=editor.vegetation_mix.duplicate(true)
	check(mix.size()==2 and mix["0"].densities.Trees==100 and mix["1"].densities.Grass==100,"separate UI recipes retained")
	check(await app.apply_asset_choices({},"original",{},mix),"apply disjoint recipes")
	validate_layers(app.current_world)
	var separated_records:=records(app.current_world.get_node("Vegetation"))
	check(separated_records.get("Trees",[]).size()==51 and separated_records.get("Grass",[]).size()==5761,"Ember Vale disjoint placements")
	check(await app.import_studio_world(overlap),"actual two-node fully-overlapping Studio ZIP")
	var source: Dictionary=app.source_world
	check(source.vegetation_zones.zones.size()==2 and source.vegetation_zones.zones[0].weights==source.vegetation_zones.zones[1].weights,"two identical exported masks retained")
	app.open_asset_panel()
	await process_frame
	editor=app.asset_panel
	panel=editor.vegetation_panel
	check(panel.zone_picker.item_count==2 and panel.zone_title.text.ends_with("2 zones") and panel.zone_buttons.size()==2,"both overlapping zones and count shown")
	configure_recipe(panel,0,"Trees")
	configure_recipe(panel,1,"Grass")
	mix=editor.vegetation_mix.duplicate(true)
	editor.apply_button.pressed.emit()
	var deadline:=Time.get_ticks_msec()+20000
	while is_instance_valid(app.asset_panel) and Time.get_ticks_msec()<deadline: await process_frame
	check(app.vegetation_mix==mix and not is_instance_valid(app.asset_panel),"actual apply button commits both overlapping nodes")
	validate_layers(app.current_world)
	var r:=records(app.current_world.get_node("Vegetation"))
	check(r.get("Trees",[]).size()==OVERLAP_TREES and r.get("Grass",[]).size()==OVERLAP_GRASS,"Ember Vale overlap retains both layers after grounding")
	print("OVERLAP COUNTS ",r.get("Trees",[]).size()," trees, ",r.get("Grass",[]).size()," grass")
	var expected:=fingerprint(app.current_world.get_node("Vegetation"))
	check(app.save_project(args[2]),"export both overlapping layers")
	check(await app.import_studio_world(overlap),"same overlapping world reopened")
	check(app.vegetation_mix==mix and fingerprint(app.current_world.get_node("Vegetation"))==expected,"same saved recipes reproduce exact result")
	# Same-category overlap is a weighted union, not the sum of two grids.
	var both: Dictionary={"0":recipe(config,source,0,"Grass"),"1":recipe(config,source,1,"Grass")}
	both["0"].variation=0
	both["0"].random_rotation=false
	check(await app.apply_asset_choices({},"original",{},both),"both nodes choose same category")
	r=records(app.current_world.get_node("Vegetation"))
	var seen: Dictionary={}
	var owners: Dictionary={0:0,1:0}
	var valid:=true
	for item in r.get("Grass",[]):
		var zone:=int(item.zone)
		owners[zone]+=1
		var key:=str(item.position)
		valid=valid and not seen.has(key)
		seen[key]=true
		if zone==0: valid=valid and is_equal_approx(float(item.scale),1.0) and is_zero_approx(float(item.yaw))
	check(owners[0]>100 and owners[1]>100,"both same-category zone recipes get contributions")
	check(valid and r.get("Grass",[]).size()<=32000 and int(app.current_world.get_node("Vegetation").get_meta("scatter_triangle_count",0))<=4200000,"same category still bounded; selected recipe transforms honored")
	var zones: Array[Dictionary]=scatter.zones_for(source)
	both["0"].densities.Grass=20
	check(scatter.category_at(Vector2(.5,.5),zones,true,both,"Grass",.01)==Vector2(0,1),"weaker recipe contributes without lowering union coverage")
	check(scatter.category_at(Vector2(.5,.5),zones,true,both,"Grass",.99)==Vector2(1,1),"stronger recipe also contributes")
	# Different requested spacings in overlapping actual Studio zones keep
	# one bounded grid while the finer recipe contributes more instances.
	both["0"].densities.Grass=100
	both["0"].spacing.Grass=1.6
	both["1"].spacing.Grass=.4
	check(await app.apply_asset_choices({},"original",{},both),"overlap with independently adjustable zone spacing")
	r=records(app.current_world.get_node("Vegetation"))
	owners={0:0,1:0}
	for item in r.get("Grass",[]): owners[int(item.zone)]+=1
	check(owners[0]>100 and owners[1]>owners[0]*3 and r.get("Grass",[]).size()<=32000,"finer overlapping target contributes more, no stacked grid")
	print("R21 overlap spacing: 1.6m zone ",owners[0]," / .4m zone ",owners[1])

	var grass_only: Dictionary={"0":recipe(config,source,0,"Grass")}
	check(await app.apply_asset_choices({},"original",{},grass_only),"legacy forest overlaps configured grass")
	var veg: Node3D=app.current_world.get_node("Vegetation")
	check(int(veg.get_meta("tree_count",0))>0 and int(veg.get_meta("scatter_tree_count",0))==0 and records(veg).get("Grass",[]).size()>100,"unconfigured forest node survives grass-only overlay")
	check(await app.apply_asset_choices({},"original",{},{"0":recipe(config,source,0,"Trees")}),"explicit tree recipe with default overlapping forest")
	veg=app.current_world.get_node("Vegetation")
	check(int(veg.get_meta("tree_count",0))==int(veg.get_meta("scatter_tree_count",0)) and int(veg.get_meta("tree_count",0))>0,"explicit tree mix replaces overlapping legacy trees")
	DirAccess.remove_absolute(app.asset_choices.path)
	print("VEGETATION OVERLAP: ",errors.size()," errors / ",checks," checks")
	quit(0 if errors.is_empty() else 1)
