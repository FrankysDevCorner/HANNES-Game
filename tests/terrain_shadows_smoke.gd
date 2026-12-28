extends SceneTree
# Standard fixture or the optional local path to an editable world (not shipped).
const Lighting=preload("res://scripts/environment_lighting.gd")
const Profiles=preload("res://scripts/environment_profiles.gd")
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
	else: print("PASS ",label)

func single_map(sun:DirectionalLight3D,distance:float)->bool:
	return sun.directional_shadow_mode==DirectionalLight3D.SHADOW_ORTHOGONAL and is_equal_approx(sun.directional_shadow_max_distance,distance) and is_zero_approx(sun.directional_shadow_pancake_size) and is_equal_approx(sun.directional_shadow_fade_start,.9)

func run()->void:
	var golden:=Profiles.preset("Golden Hour")
	var daylight:=Profiles.defaults()
	var test_world:=Node3D.new()
	var sun:=DirectionalLight3D.new()
	var player:=Node3D.new()
	player.name="Player"
	test_world.add_child(player)
	var camera:=Camera3D.new()
	camera.name="Eyes"
	player.add_child(camera)
	check(ProjectSettings.get_setting("rendering/lights_and_shadows/tighter_shadow_caster_culling")==false,"conservative caster culling")
	for span in [Vector3(10,0,10),Vector3(100,20,100),Vector3(500,18.563,500),Vector3(1000,100,100),Vector3(1000,1000,1000)]:
		test_world.set_meta("terrain_shadow_span",span)
		Lighting.apply_sun_shadows(test_world,sun,golden)
		var distance:=sun.directional_shadow_max_distance
		check(single_map(sun,maxf(100.0,ceilf((span.length()+50.0)/.9))) and distance*sun.directional_shadow_fade_start>=span.length()+49.99 and camera.far>=distance,"fade beyond opposite terrain corners and camera far clip "+str(span))
		Lighting.apply_sun_shadows(test_world,sun,daylight)
		check(single_map(sun,distance),"unchanged coverage when sun angle changes "+str(span))
	var no_shadows:=golden.duplicate(true)
	no_shadows.shadows=false
	Lighting.apply_sun_shadows(test_world,sun,no_shadows)
	check(not sun.shadow_enabled,"explicit shadow toggle preserved")
	sun.free()
	test_world.free()
	var args:=OS.get_cmdline_user_args()
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	var prefix:="user://r50-shadow-test-"+str(Time.get_ticks_usec())
	app.asset_choices.path=prefix+"-assets.cfg"
	app.rules_store.path=prefix+"-rules.cfg"
	app.environment_store.path=prefix+"-env.cfg"
	app.audio_store.path=prefix+"-audio.cfg"
	var external:=args.size()>0 and args[0].ends_with(".hannesworld")
	if external:
		check(await app.load_editable_world(FileAccess.get_file_as_bytes(args[0])),"load exact saved world")
	else:
		var fixture:="res://fixtures/studio-neutral-anchors.zip" if args.is_empty() else args[0]
		check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixture)),"import original chunked fixture")
		check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,app.anchor_transforms,app.vegetation_mix,app.render_settings,app.pack_id,5.0,1.0),"stretch world to 500 metres")
		check(app.apply_environment(golden),"apply Golden Hour")
	if app.current_world==null or errors>0: quit(1);return
	var world:Node3D=app.current_world
	var terrain:Node=world.get_node("Terrain")
	var chunks:=terrain.get_child_count()
	var span:Vector3=world.get_meta("terrain_shadow_span")
	var profile:Dictionary=app.environment_profile.duplicate(true)
	var light:DirectionalLight3D=world.get_node("Sun")
	var distance:=Lighting.shadow_distance(span)
	check(is_equal_approx(span.x,500.0) and is_equal_approx(span.z,500.0) and chunks>1,"real scaled chunked terrain; span="+str(span)+", chunks="+str(chunks))
	check(single_map(light,distance) and light.shadow_enabled and is_equal_approx(light.rotation_degrees.x,-12.0),"saved Golden Hour selects whole-terrain single map with original sun angle")
	# Verify the maximum separation in the saved world's actual metre scale.
	check(distance*light.directional_shadow_fade_start>span.length() and world.get_node("Player/Eyes").far>=distance,"no distance fade boundary inside playable terrain")
	var clone:Node3D=app.snapshot.instantiate()
	check(single_map(clone.get_node("Sun"),distance) and clone.get_meta("terrain_shadow_span")==span,"packed snapshot preserves shadow policy and size")
	clone.free()
	check(app.apply_environment(daylight) and single_map(light,distance),"daylight keeps full-world coverage")
	check(app.apply_environment(profile) and single_map(light,distance),"switch back keeps full-world coverage")
	check(app.current_world==world and terrain.get_child_count()==chunks,"environment changes never rebuild terrain")
	check(app.save_project(prefix+".zip"),"export independent editable Godot project")
	var archive:=ZIPReader.new()
	if archive.open(prefix+".zip")==OK:
		check(archive.read_file("project.godot").get_string_from_utf8().contains("lights_and_shadows/tighter_shadow_caster_culling=false"),"independent project retains conservative caster culling")
		var scene_path:=""
		for name in archive.get_files():
			if name.ends_with("world.scn"):scene_path=name
		check(not scene_path.is_empty(),"export contains world scene")
		if not scene_path.is_empty():
			var path:=prefix+".scn"
			var file:=FileAccess.open(path,FileAccess.WRITE)
			file.store_buffer(archive.read_file(scene_path));file.close()
			var packed:=load(path) as PackedScene
			if packed:
				var exported:=packed.instantiate()
				check(single_map(exported.get_node("Sun"),distance),"independent exported scene stores single-map policy")
				exported.free()
			else: check(false,"independent scene loads")
			DirAccess.remove_absolute(path)
		archive.close()
	else: check(false,"export ZIP readable")
	check(app.save_editable_world(prefix+".hannesworld"),"save editable world without format change")
	check(await app.load_editable_world(FileAccess.get_file_as_bytes(prefix+".hannesworld")),"reopen editable world")
	check(app.environment_profile==profile and app.current_world.get_node("Terrain").get_child_count()==chunks and single_map(app.current_world.get_node("Sun"),distance),"saved reload preserves exact profile and chunk count; policy rederived")
	for suffix in [".zip",".hannesworld","-assets.cfg","-rules.cfg","-env.cfg","-audio.cfg"]:
		DirAccess.remove_absolute(prefix+suffix)
	print("R50 SHADOW COVERAGE: ",checks-errors,"/",checks," passed")
	quit(errors)
