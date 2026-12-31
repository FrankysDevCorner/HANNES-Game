extends SceneTree
# Also copied into independent exports; no editor preloads in standalone branch.
var errors:=0
var checks:=0
func _initialize() -> void: call_deferred("run")
func check(ok:bool,caption:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",caption)
func settle() -> void:
	await process_frame
	await process_frame
func fits(controls:Array,bounds:Rect2,caption:String) -> void:
	var good:=true
	var rects:Array[Rect2]=[]
	for control in controls:
		if not control.is_visible_in_tree(): continue
		var r:Rect2=control.get_global_rect()
		if not bounds.encloses(r): good=false;print("OUTSIDE ",control.name," ",r)
		for previous in rects:
			if r.intersects(previous): good=false;print("OVERLAP ",control.name," ",r," / ",previous)
		rects.append(r)
	check(good,caption)
func environment_matches(world:Node,profile:Dictionary) -> bool:
	var env:Environment=world.get_node("Environment").environment
	var sun:DirectionalLight3D=world.get_node("Sun")
	return env.background_mode==Environment.BG_SKY and is_equal_approx(env.background_energy_multiplier,profile.sky_energy) and is_equal_approx(env.sky_rotation.y,deg_to_rad(profile.sky_rotation)) and is_equal_approx(env.ambient_light_energy,profile.ambient_energy) and env.ambient_light_color.is_equal_approx(profile.ambient_color) and env.fog_enabled==profile.fog_enabled and is_equal_approx(env.fog_density,profile.fog_density) and env.fog_light_color.is_equal_approx(profile.fog_color) and is_equal_approx(env.fog_sky_affect,profile.fog_sky_affect) and is_equal_approx(sun.rotation_degrees.x,-profile.sun_elevation) and is_equal_approx(sun.rotation_degrees.y,profile.sun_azimuth) and is_equal_approx(sun.light_energy,profile.sun_energy) and sun.light_color.is_equal_approx(profile.sun_color) and sun.shadow_enabled==profile.shadows

func texture_valid(sky:Sky) -> bool:
	if sky==null or not sky.sky_material is PanoramaSkyMaterial: return false
	var tex:Texture2D=sky.sky_material.panorama
	return tex is ImageTexture and tex.get_width()==1536 and tex.get_height()==768 and not tex.resource_path.begins_with("res://hannes_environment/")

func standalone(mode:String) -> void:
	var scene:=load("res://world.scn") as PackedScene
	var world:=scene.instantiate()
	var env:Environment=world.get_node("Environment").environment
	var material:PanoramaSkyMaterial=env.sky.sky_material
	check(texture_valid(env.sky),"embedded original atmosphere panorama")
	check(material.panorama.get_image()!=null and not material.panorama.get_image().is_empty(),"panorama pixels present in independent project")
	check(is_equal_approx(env.fog_density,.013) and env.fog_enabled and env.fog_light_color.is_equal_approx(Color("#6d708e")),"configured fog exported")
	check(is_equal_approx(env.background_energy_multiplier,.8) and is_equal_approx(env.ambient_light_energy,.45),"configured sky and ambient energy exported")
	var sun:DirectionalLight3D=world.get_node("Sun")
	check(is_equal_approx(sun.light_energy,.55) and is_equal_approx(sun.rotation_degrees.x,-23.0) and is_equal_approx(sun.rotation_degrees.y,42.0),"configured sunlight exported")
	check(world.get_node_or_null("AtmospherePreviewCamera")==null and world.find_children("*","Control",true,false).is_empty(),"no authoring controls or camera exported")
	root.add_child(world)
	await physics_frame
	await physics_frame
	if mode=="horror":
		var h:Node=world.get_node("HorrorMode")
		check(h.ready_ok and texture_valid(h.night_sky) and h.environment_node.environment.sky==h.night_sky and h.sun.light_energy<.1 and h.torch.visible,"portable horror dark sky and flashlight")
	elif mode=="experiment":
		check(world.get_node("Player").enabled and world.get_node("Environment").environment==env,"independent Experiment starts with configured atmosphere")
	else:
		var names:Dictionary={"action":"ActionMode","survival":"SurvivalMode","exploration":"ExplorationMode"}
		var mission:Node=world.get_node(names[mode])
		check(mission.ready_ok and world.get_node("Environment").environment==env,"independent mission starts with configured atmosphere")
	print("R32 ATMOSPHERE STANDALONE ",mode,": ",errors," errors / ",checks," checks")
	quit(errors)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="standalone":
		await standalone(args[1]);return
	if args.size()!=3: quit(1);return
	root.size=Vector2i(1280,720)
	var Profiles=load("res://scripts/environment_profiles.gd")
	var Lighting=load("res://scripts/environment_lighting.gd")
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.environment_store.path="user://r32-environment-test.cfg"
	if FileAccess.file_exists(app.environment_store.path): DirAccess.remove_absolute(app.environment_store.path)
	var fallback:Dictionary=Profiles.defaults()
	check(Profiles.validated({"sky":"external","sun_energy":NAN,"fog_density":3.0,"ambient_color":Color(3,0,0)})==fallback,"malformed fields fail closed to defaults")
	var cache=Profiles.new()
	cache.path="user://r32-environment-cache.cfg"
	if FileAccess.file_exists(cache.path): DirAccess.remove_absolute(cache.path)
	for i in range(33): cache.write_world(str(i),fallback)
	check(cache.read_world("0")==fallback and not cache.config().has_section("world_0") and cache.config().has_section("world_32"),"bounded 32-world cache")
	for i in range(16): cache.write_preset("Test "+str(i),fallback)
	check(cache.read_presets().size()==16 and not cache.write_preset("Overflow",fallback),"bounded 16 named presets")
	check(not cache.write_preset("Cloudy Day",fallback) and not cache.write_preset("../bad",fallback),"invalid and builtin names rejected")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import Studio fixture")
	await settle()
	var world:Node3D=app.current_world
	var snapshot:PackedScene=app.snapshot
	var terrain:Node=world.get_node("Terrain")
	var player:Node3D=world.get_node("Player")
	var original_home:Transform3D=player.home
	var original_rules:Dictionary=app.mode_rules.duplicate(true)
	var original_key:String=app.rules_key
	check(app.environment_profile==fallback and environment_matches(world,fallback),"Cloudy Day is the new default")
	check(texture_valid(world.get_node("Environment").environment.sky),"default sky has embedded full panorama")
	app.tools_button.pressed.emit()
	check(app.environment_button.is_visible_in_tree() and app.navigation.visible,"Environment in Edit World")
	app.environment_button.pressed.emit()
	await settle()
	var panel:Control=app.environment_panel
	check(panel!=null and not app.navigation.visible and not player.enabled and root.get_camera_3d()==panel.camera,"live terrain preview camera, gameplay locked")
	check(panel.fields.size()==Profiles.BASE.size() and panel.tabs.get_tab_count()==3,"all 16 environment properties across three tabs")
	fits([panel.toolbar,panel.dock,panel.footer],root.get_visible_rect(),"environment panels do not overlap")
	for i in range(3):
		panel.tabs.current_tab=i
		await settle()
		fits(panel.fields.values(),panel.dock.get_global_rect(),"environment tab "+str(i)+" geometry")
	var sky_images:Array=[]
	for name in Profiles.BUILTINS:
		var profile:Dictionary=Profiles.preset(name)
		panel.load_profile(profile)
		await settle()
		var sky:Sky=world.get_node("Environment").environment.sky
		check(environment_matches(world,profile),"live preset "+name)
		if profile.sky=="clear":
			check(sky.sky_material is ProceduralSkyMaterial,"editable original sky material")
		else:
			check(texture_valid(sky),"embedded "+name+" panorama")
			sky_images.append(sky.sky_material.panorama.get_image().get_data().hex_encode().sha256_text())
	check(sky_images.size()==5 and sky_images.all(func(hash): return sky_images.count(hash)==1),"five distinct sky textures")
	check(app.snapshot==snapshot and app.current_world==world and app.environment_profile==fallback,"preview never commits or rebuilds")
	var preview_sky:Sky=world.get_node("Environment").environment.sky
	panel.fields.sun_energy.value=.55
	check(world.get_node("Environment").environment.sky==preview_sky and is_equal_approx(world.get_node("Sun").light_energy,.55),"lighting preview reuses sky texture")
	panel.tabs.current_tab=1
	panel.time_picker.select(3)
	panel.time_picker.item_selected.emit(3)
	check(panel.draft.sky=="golden" and panel.draft.sun_elevation==8.0 and panel.draft.fog_enabled,"sunset time shortcut edits sky/light without changing fog")
	check(not app.save_project(args[1]+"/draft.zip"),"export refuses preview draft")
	check(not await app.select_game_mode(2),"mission blocked while environment draft open")
	app.open_rules_panel()
	check(app.rules_panel==null,"other editors blocked")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.environment_panel==null and app.snapshot==snapshot and environment_matches(world,fallback),"cancel restores exact committed lighting")
	check(root.get_camera_3d()==player.get_node("Eyes") and player.enabled and app.navigation.visible,"cancel restores player camera")
	app.open_environment_panel()
	await settle()
	panel=app.environment_panel
	panel.load_profile(Profiles.preset("Alien World"))
	panel.fields.sky_energy.value=.8
	panel.fields.sky_rotation.value=25.0
	panel.fields.sun_elevation.value=23.0
	panel.fields.sun_azimuth.value=42.0
	panel.fields.sun_energy.value=.55
	panel.fields.ambient_energy.value=.45
	panel.fields.fog_density.value=.013
	panel.fields.fog_color.color=Color("#6d708e")
	panel.fields.fog_color.color_changed.emit(Color("#6d708e"))
	var custom:Dictionary=panel.draft.duplicate(true)
	check(environment_matches(world,custom),"actual numeric/color controls update scene")
	panel.preset_name.text="Franky Atmosphere"
	panel.save_preset_button.pressed.emit()
	check(app.environment_store.read_presets().get("Franky Atmosphere")==custom,"save reusable named preset")
	panel.load_profile(Profiles.defaults())
	panel.select_preset(panel.presets.item_count-1)
	check(panel.draft==custom,"saved preset recalls full profile")
	var invalid:Dictionary=custom.duplicate(true)
	invalid.sky="unrecognized"
	check(not app.apply_environment(invalid) and app.snapshot==snapshot,"invalid apply cannot commit")
	player.global_position+=Vector3(3,0,3)
	panel.apply_button.pressed.emit()
	await settle()
	check(app.environment_profile==custom and app.environment_store.read_world(original_key)==custom,"Apply commits and saves")
	check(app.current_world==world and world.get_node("Terrain")==terrain and app.snapshot!=snapshot and player.global_position.distance_to(original_home.origin)>1,"lighting commit never rebuilds terrain or moves player")
	var clone:Node3D=app.snapshot.instantiate()
	check(clone.get_node("Player").transform.is_equal_approx(original_home) and environment_matches(clone,custom),"committed scene retains original spawn and custom environment")
	check(texture_valid(clone.get_node("Environment").environment.sky),"portable snapshot has embedded sky")
	clone.free()
	check(app.mode_rules==original_rules and app.rules_key==original_key,"game rules not altered")
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,app.anchor_transforms,app.vegetation_mix,app.render_settings,"wasteland") and app.environment_profile==custom and environment_matches(app.current_world,custom),"pack rebuild preserves per-world atmosphere")
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,app.anchor_transforms,app.vegetation_mix,app.render_settings,"default"),"restore Original pack")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])) and app.environment_profile==custom and environment_matches(app.current_world,custom),"same world import recalls atmosphere")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[2])) and app.environment_profile==fallback,"different world defaults separately")
	check(app.environment_store.read_presets().get("Franky Atmosphere")==custom,"named presets shared across worlds")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"return to fixture")
	var ids:=["experiment","horror","action","survival","exploration"]
	for i in range(5):
		check(await app.select_game_mode(i),"start "+ids[i])
		await settle()
		if i==1:
			var h:Node=app.horror
			check(h!=null and texture_valid(h.night_sky) and h.environment_node.environment.sky==h.night_sky and h.sun.light_energy<.1 and h.torch.visible,"Horror uses selected dark/alien sky while keeping flashlight lighting")
		else: check(environment_matches(app.current_world,custom),"configured atmosphere in "+ids[i])
		check(app.save_project(args[1]+"/"+ids[i]+".zip"),"export "+ids[i])
		if i!=0:
			check(not app.environment_button.visible,"editor unavailable in mission "+ids[i])
			check(await app.select_game_mode(0) and environment_matches(app.current_world,custom),"mode exit restores chosen atmosphere")
	app.open_environment_panel()
	await settle()
	panel=app.environment_panel
	panel.preset_name.text="Franky Atmosphere"
	panel.request_delete()
	check(panel.confirm_delete.visible,"explicit preset delete confirmation")
	panel.confirm_delete.get_ok_button().pressed.emit()
	await settle()
	check(not app.environment_store.read_presets().has("Franky Atmosphere") and app.environment_profile==custom,"delete preset leaves saved world intact")
	app.close_environment_panel()
	print("R32 ENVIRONMENT: ",errors," errors / ",checks," checks")
	quit(errors)
