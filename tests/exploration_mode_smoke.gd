extends SceneTree
# Also copied unchanged into the independent exported Godot project.
var failures:=0
var checks:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func teleport(mode: Node,foot: Vector3) -> void:
	mode.player.global_position=foot+Vector3.UP*1.1
	mode.player.velocity=Vector3.ZERO
func key(mode: Node,code: Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	mode._input(event)
func validate_mission(mode: Node) -> void:
	var m: Dictionary=mode.mission
	var pts: PackedVector3Array=m.positions
	check(mode.ready_ok and pts.size()>4 and pts.size()<=1225,"bounded navigable component")
	check(mode.sites.size()==4 and m.sites.size()==4 and m.names.size()==4,"four survey stations")
	var graph:=AStar3D.new()
	for i in pts.size(): graph.add_point(i,pts[i])
	var edges: PackedInt32Array=m.edges
	for i in range(0,edges.size(),2):
		if not graph.are_points_connected(edges[i],edges[i+1]): graph.connect_points(edges[i],edges[i+1])
	var used: Dictionary={0:true}
	var reachable:=true
	for index in m.sites:
		if used.has(index) or graph.get_point_path(0,index).is_empty(): reachable=false
		used[index]=true
	check(reachable and used.size()==5,"distinct reachable stations")
	check(pts[m.sites[0]].y>=pts[m.sites[1]].y,"high ground and low ground reflect sampled elevation")
	check(mode.marker_mesh.get_surface_count()>0 and mode.sites.all(func(s): return s.node.get_child_count()==4),"real embedded survey marker at each grounded pedestal")
	check(mode.surveyed==0 and not mode.complete and mode.player.enabled and not mode.map_open and mode.sites.all(func(s): return not s.visited),"fresh playable expedition")
	var pixels: PackedByteArray=m.map_pixels
	check(m.map_resolution==64 and pixels.size()==64*64*4 and m.map_size.x>0 and m.map_size.y>0,"bounded 4096 terrain samples and map extent")
	var colors: Dictionary={}
	var water_count:=0
	var opaque:=true
	for i in range(0,pixels.size(),4):
		var color:=Vector3i(pixels[i],pixels[i+1],pixels[i+2])
		colors[color]=true
		if pixels[i+2]>pixels[i+1] and pixels[i+1]>pixels[i] and pixels[i+2]>100: water_count+=1
		if pixels[i+3]!=255: opaque=false
	check(colors.size()>8 and opaque and m.map_max>m.map_min,"real elevation variation and opaque topographic map")
	check(water_count>0,"data-derived water coloring on fixture")
	check(mode.map_texture.texture!=null and mode.map_texture.texture.get_width()==64 and mode.map_texture.texture.get_height()==64,"embedded map texture reconstructed")
	print("EXPLORATION SURVEY ",pts.size()," graph points, ",mode.sites.size()," stations, ",colors.size()," map colors, ",water_count," water samples")
func map_geometry(mode: Node) -> void:
	mode.set_map_open(true)
	await process_frame
	await process_frame
	var vp:=root.get_visible_rect()
	var map_rect: Rect2=mode.map_panel.get_global_rect()
	var frame_rect: Rect2=mode.map_frame.get_global_rect()
	var texture_rect: Rect2=mode.map_texture.get_global_rect()
	check(vp.encloses(map_rect) and map_rect.encloses(frame_rect) and frame_rect.encloses(texture_rect),"map layout fits viewport")
	var dimensions: Vector2=mode.mission.map_size
	check(is_equal_approx(texture_rect.size.x/texture_rect.size.y,dimensions.x/dimensions.y),"actual terrain aspect ratio retained")
	var north_west:=Vector3(-dimensions.x*.5,0,-dimensions.y*.5)
	var south_east:=Vector3(dimensions.x*.5,0,dimensions.y*.5)
	check(mode.map_point(north_west).is_equal_approx(mode.map_texture.position) and mode.map_point(south_east).is_equal_approx(mode.map_texture.position+mode.map_texture.size),"world to map coordinates correct at both corners")
	var aligned:=true
	for i in mode.sites.size():
		var marker: Panel=mode.map_markers[i]
		var center: Vector2=marker.position+marker.size*.5
		if not center.is_equal_approx(mode.map_point(mode.sites[i].node.global_position)): aligned=false
	check(aligned,"all station markers align with sampled map")
	check(mode.player_marker.position.is_equal_approx(mode.map_point(mode.feet())-mode.player_marker.size*.5),"player position aligned on map")
	check(mode.close_button.visible and mode.journal_labels.size()==4 and map_rect.encloses(mode.close_button.get_global_rect()),"close action and complete journal visible")
	for label in mode.journal_labels:
		check(map_rect.encloses(label.get_global_rect()) and not frame_rect.intersects(label.get_global_rect()),"journal entry inside panel and outside map")
	check(map_rect.encloses(mode.map_position_label.get_global_rect()) and not frame_rect.intersects(mode.map_position_label.get_global_rect()),"position information fits journal column")
	mode.set_map_open(false)
func gameplay(mode: Node) -> void:
	teleport(mode,mode.positions[0])
	check(not mode.record_nearby() and mode.surveyed==0,"cannot record remotely")
	teleport(mode,mode.sites[0].node.global_position)
	check(mode.sites[0].label.text.begins_with("SURVEY") and mode.nearest_site(mode.RANGE).number==0,"unrecorded station visible and nearby")
	key(mode,KEY_M)
	check(mode.map_open and mode.map_overlay.visible and not mode.player.enabled and not mode.survey_requested,"M opens map and disables movement")
	key(mode,KEY_E)
	check(not mode.survey_requested and not mode.record_nearby() and mode.surveyed==0,"map blocks survey interaction")
	key(mode,KEY_ESCAPE)
	check(not mode.map_open and not mode.map_overlay.visible and mode.player.enabled,"Esc closes map and restores movement")
	check(mode.record_nearby() and mode.surveyed==1 and mode.sites[0].visited,"nearby station records")
	check(mode.sites[0].label.text.contains(mode.sites[0].name) and mode.sites[0].material.albedo_color.is_equal_approx(mode.SURVEYED),"recorded station changes world label and color")
	check(mode.journal_labels[0].text.contains(mode.sites[0].name) and mode.journal_labels[0].text.contains("Elevation"),"journal adds actual station name and height")
	check(not mode.record_nearby() and mode.surveyed==1,"repeat record is idempotent")
	teleport(mode,mode.sites[1].node.global_position)
	check(mode.record_nearby() and mode.surveyed==2 and not mode.complete,"any order can record another station")
	teleport(mode,mode.sites[3].node.global_position)
	check(mode.record_nearby() and mode.surveyed==3,"record third station out of order")
	teleport(mode,mode.sites[2].node.global_position)
	check(mode.record_nearby() and mode.surveyed==4 and mode.complete and mode.player.enabled,"complete survey remains free roam")
	check(mode.objective_label.text.contains("FREE EXPLORATION") and mode.journal_title.text.contains("4/4"),"completion and journal status")
	check(mode.sites.all(func(s): return s.visited) and mode.nearest_site().is_empty(),"no unrecorded target remains")
	check(not mode.record_nearby() and mode.surveyed==4,"completed survey stays idempotent")
	mode.set_map_open(true)
	check(mode.journal_labels.all(func(l): return l.text.contains("Elevation")),"all recorded elevations visible")
	mode.close_button.pressed.emit()
	check(not mode.map_open and mode.player.enabled,"map close button functional")
	key(mode,KEY_R)
	check(mode.surveyed==0 and not mode.complete and mode.sites.all(func(s): return not s.visited) and mode.player.enabled and not mode.map_open,"R resets all stations and restores player")
	check(mode.journal_labels.all(func(l): return l.text.contains("Not recorded")),"reset clears journal")
	check(mode.player.home.origin.is_equal_approx(mode.positions[0]+Vector3.UP*1.1),"reset returns to survey spawn")
func run() -> void:
	root.size=Vector2i(1280,720)
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var scene: PackedScene=load("res://world.scn")
		var world:=scene.instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		var mode:=world.get_node("ExplorationMode")
		validate_mission(mode)
		check(world.find_children("*","MultiMeshInstance3D",true,false).size()>0,"portable vegetation instancing")
		await map_geometry(mode)
		gameplay(mode)
		print("EXPLORATION STANDALONE: %d errors / %d checks"%[failures,checks])
		quit(failures)
		return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://exploration-mode-test.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import actual Studio world")
	var recipe: Dictionary=load("res://scripts/vegetation_config.gd").default_recipe(app.source_world,0)
	recipe.densities.Grass=20
	recipe.spacing.Grass=1.5
	var rendering: Dictionary=load("res://scripts/vegetation_render_config.gd").defaults()
	rendering.mode="instanced"
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,{"0":recipe},rendering),"real terrain instancing available")
	var world: Node3D=app.current_world
	var snapshot: PackedScene=app.snapshot
	var day: Environment=world.get_node("Environment").environment
	var home: Transform3D=world.get_node("Player").home
	check(load("res://scripts/game_rules.gd").TITLES[3]=="Exploration" and app.game_mode==0,"fifth game mode without modifying default")
	check(await app.select_game_mode(4),"start Exploration")
	if not is_instance_valid(app.exploration):
		print("EXPLORATION ERROR ",app.status.text)
		quit(1)
		return
	var mode: Node=app.exploration
	var first_mission: Dictionary=mode.mission.duplicate(true)
	check(app.current_world==world and app.snapshot==snapshot and app.game_mode==4 and world.get_node("Environment").environment==day,"survey keeps original daylight world and snapshot unchanged")
	validate_mission(mode)
	await map_geometry(mode)
	gameplay(mode)
	teleport(mode,mode.sites[0].node.global_position)
	mode.record_nearby()
	mode.set_map_open(true)
	check(app.save_project(args[1]),"export independent fresh survey even while map open")
	check(await app.select_game_mode(3) and app.game_mode==3 and not world.has_node("ExplorationMode"),"Exploration to Survival closes map and removes prior mode")
	check(await app.select_game_mode(2) and app.game_mode==2 and not world.has_node("SurvivalMode"),"Survival to Action retained")
	check(await app.select_game_mode(1) and app.game_mode==1 and not world.has_node("ActionMode"),"Action to Horror retained")
	check(await app.select_game_mode(4) and app.game_mode==4 and not world.has_node("HorrorMode") and world.get_node("Environment").environment==day,"Horror to Exploration restores daylight")
	check(app.exploration.mission==first_mission and app.exploration.surveyed==0 and not app.exploration.map_open,"deterministic map and locations, fresh journal")
	check(await app.select_game_mode(0) and app.game_mode==0 and app.snapshot==snapshot and not world.has_node("ExplorationMode") and world.get_node("Player").home==home and app.asset_button.visible,"Experiment restores original spawn and editor")
	var packs: RefCounted=app.asset_library.packs
	check(packs.role("survey_marker","default")=="survival.compass_open","default semantic survey role")
	var manifest:={"format":"hannes-asset-pack","version":1,"id":"survey-theme","name":"Survey test","author":"HANNES test","license":"MIT","notice":"Test-only mapping.","models":[],"roles":{"survey_marker":"survival.compass_closed","campfire":"survival.bonfire_fire","relay":"survival.radio","weapon":"survival.flare_gun"}}
	check(packs.import_bytes(JSON.stringify(manifest).to_utf8_buffer(),false)=="survey-theme" and packs.role("survey_marker","survey-theme")=="survival.compass_closed","new role accepted alongside prior modes")
	check(await app.apply_asset_choices(app.anchor_choices,"original",app.anchor_transforms,app.vegetation_mix,app.render_settings,"survey-theme"),"themed world applies")
	check(await app.select_game_mode(4) and app.exploration.marker_mesh!=null,"themed Exploration starts")
	check(await app.select_game_mode(0),"return from themed expedition")
	var tiny:={"name":"Tiny Experiment","terrain":{"width":2,"height":2,"size_x":3.0,"size_z":3.0,"height_scale":1.0,"height_offset":0.0},"samples":PackedFloat32Array([0,0,0,0]),"spawn":[.5,.5],"spawn_yaw":0,"buildings":[],"bridges":[]}
	check(await app.accept_world(tiny),"tiny Experiment still opens")
	check(not await app.select_game_mode(4) and app.game_mode==0 and is_instance_valid(app.current_world),"unsuitable world fails safely")
	DirAccess.remove_absolute(app.asset_choices.path)
	print("EXPLORATION MODE: %d errors / %d checks"%[failures,checks])
	quit(failures)
