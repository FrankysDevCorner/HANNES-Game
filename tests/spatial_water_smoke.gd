extends SceneTree
## R35: real water geometry, actual UI and detached/portable playback.
var errors:=0
var checks:=0
func _initialize() -> void: call_deferred("run")
func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)
func settle() -> void:
	await process_frame
	await process_frame
func water_player(world:Node) -> Node:
	return world.get_node_or_null("Ambience/water")
func stop_audio(world:Node) -> void:
	if world.has_node("Ambience"):
		for player in world.get_node("Ambience").get_children(): player.stop()
func valid_player(p:Node,range_m:float) -> bool:
	return p is AudioStreamPlayer3D and p.max_distance==range_m and p.stream is AudioStreamWAV and not p.stream.stereo and p.stream.format==AudioStreamWAV.FORMAT_16_BITS and p.stream.mix_rate==24000 and p.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and p.stream.loop_end==p.stream.data.size()/2 and p.autoplay and not p.water_points.is_empty() and p.water_points.size()<=2500
func standalone(mode:String) -> void:
	var scene:=load("res://world.scn") as PackedScene
	var world:=scene.instantiate()
	var p:=water_player(world)
	var range_m:=42.0 if mode=="experiment" else 18.0
	check(valid_player(p,range_m),"embedded mono range, positions and script")
	check(p.get_script().resource_path=="res://scripts/spatial_water_player.gd" and FileAccess.file_exists("res://scripts/spatial_water_player.gd"),"portable script included")
	check(not world.has_node("AudioStudio"),"no authoring controls")
	world.free()
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await scene_changed
	world=current_scene
	await physics_frame
	await physics_frame
	p=water_player(world)
	check(valid_player(p,range_m) and p.playing and p.update_timer!=null and p.update_timer.wait_time==.2,"actual main scene loop and timer")
	check(p.water_points.has(world.to_local(p.global_position)),"source is on a sampled surface")
	if mode=="experiment": check(world.get_node("Player").enabled,"experiment starts")
	else: check(world.get_node("HorrorMode").ready_ok,"horror starts")
	stop_audio(world)
	await create_timer(.25).timeout
	print("R35 SPATIAL STANDALONE ",mode,": ",errors," errors / ",checks," checks")
	quit(errors)
func pick(panel:Control,name:String) -> bool:
	for i in panel.presets.item_count:
		if panel.presets.get_item_text(i)==name:
			panel.presets.select(i)
			panel.presets.item_selected.emit(i)
			return true
	return false
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="standalone":
		await standalone(args[1]);return
	if args.size()!=4: quit(1);return
	root.size=Vector2i(1280,720)
	var Profiles=load("res://scripts/audio_profiles.gd")
	var Mixer=load("res://scripts/audio_mixer.gd")
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.audio_store.path="user://r35-audio-test.cfg"
	if FileAccess.file_exists(app.audio_store.path): DirAccess.remove_absolute(app.audio_store.path)
	var legacy:Dictionary=Profiles.BASE.duplicate(true)
	legacy.water=88
	var old_file:=ConfigFile.new()
	old_file.set_value("world_legacy","version",1)
	old_file.set_value("world_legacy","mixes",{"world":legacy,"modes":{"horror":legacy,"action":{"water":77}}})
	old_file.set_value("presets","version",1)
	old_file.set_value("presets","items",{"Legacy mix":legacy})
	check(old_file.save(app.audio_store.path)==OK,"legacy config fixture")
	var migrated:Dictionary=app.audio_store.read_world("legacy")
	check(migrated.world.water==88 and not migrated.world.water_spatial and migrated.world.water_range==30,"legacy world keeps nonspatial playback")
	check(migrated.modes.horror==migrated.world and not migrated.modes.has("action"),"legacy valid mode override migrated; invalid rejected")
	check(app.audio_store.read_presets().get("Legacy mix")==migrated.world,"legacy named preset migrated")
	check(app.audio_store.write_world("legacy",migrated) and app.audio_store.read_world("legacy")==migrated,"upgrade persists without losing values")
	check(Profiles.validated({"water_spatial":1,"water_range":999})==Profiles.defaults().world,"invalid range/style sanitized")
	check(Profiles.validated({"water_spatial":true,"water_range":8}).water_range==8 and Profiles.validated({"water_range":80}).water_range==80,"range boundaries")
	var pcm:AudioStreamWAV=Mixer.stream_for("water_spatial")
	check(pcm!=null and not pcm.stereo and pcm.loop_end==pcm.data.size()/2 and pcm.get_length()==Mixer.stream_for("water").get_length(),"mono loop derived from existing water")
	var water_bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(water_bytes),"authored river world imports")
	var world:Node3D=app.current_world
	var points:PackedVector3Array=Mixer.water_points(world)
	check(points.size()>5 and points.size()<=2500,"bounded populated water samples")
	check(world.get_node("Water").get_child_count()==2 and world.has_node("Water/River_01"),"existing river and water geometry preserved")
	var level:float=world.get_node("Water/WaterLevel").position.y
	var river_count:=0
	var plane_count:=0
	var plane_valid:=true
	for p in points:
		if is_equal_approx(p.y,level):
			plane_count+=1
			var h:float=app.glb_builder.height_at(p.x/100.0+.5,p.z/100.0+.5)
			plane_valid=plane_valid and is_finite(h) and h<level
		else: river_count+=1
	check(river_count>0,"generated river contributes samples")
	check(plane_valid and plane_count==0,"entirely buried water plane has no sound positions")
	check(points==Mixer.water_points(world),"sample positions remain deterministic")
	var original:PackedScene=app.snapshot
	app.open_audio_panel()
	await settle()
	var panel:Control=app.audio_panel
	check(panel.water_style.item_count==2 and panel.water_point_count==points.size(),"3D playback controls exposed")
	check(panel.get_global_rect().encloses(panel.water_range.get_global_rect()) and panel.get_global_rect().encloses(panel.water_status.get_global_rect()),"spatial controls fit editor")
	check(pick(panel,"Riverside") and water_player(world) is AudioStreamPlayer,"existing 2D preset maintained")
	check(pick(panel,"Spatial riverside") and valid_player(water_player(world),30.0),"spatial preset creates one 3D source")
	var player:Node=water_player(world)
	check(player.playing and player.water_points==points and player.update_timer.wait_time==.2,"active positional audio uses native timer")
	check(world.get_node("Ambience").get_child_count()==3,"two background layers plus one positional loop")
	panel.water_range.value=42
	check(water_player(world)==player and player.max_distance==42.0 and player.playing,"distance edit preserves loop")
	check(player.nearest(points[0])==points[0] and player.nearest(points[-1])==points[-1],"nearest sample selection")
	var camera:=root.get_camera_3d()
	var avatar:Node3D=world.get_node("Player")
	avatar.position=points[-1]+Vector3(0,1.0,0)
	await settle()
	await create_timer(.25).timeout
	check(player.global_position.is_equal_approx(world.to_global(player.nearest(world.to_local(camera.global_position)))),"source tracks actual camera position")
	check(app.snapshot==original and not app.audio_config.world.water_spatial,"preview not committed")
	panel.preview_button.pressed.emit()
	check(not world.has_node("Ambience"),"stop preview stops spatial playback")
	panel.preview_button.pressed.emit()
	check(valid_player(water_player(world),42.0),"resume spatial preview")
	panel.targets.select(1)
	panel.targets.item_selected.emit(1)
	check(panel.is_inherited() and panel.water_style.disabled and not panel.water_range.editable and valid_player(water_player(world),42.0),"mode inherits spatial settings")
	panel.inherit.button_pressed=false
	panel.water_range.value=18
	check(panel.draft.world.water_range==42 and panel.draft.modes.horror.water_range==18 and valid_player(water_player(world),18.0),"mode override independent")
	panel.preset_name.text="Near stream"
	panel.save_preset_button.pressed.emit()
	check(app.audio_store.read_presets()["Near stream"].water_range==18,"spatial preset stored")
	var configured:Dictionary=panel.draft.duplicate(true)
	panel.apply_button.pressed.emit()
	await settle()
	check(app.audio_config==configured and valid_player(water_player(world),42.0) and app.current_world==world,"apply restores world mix without rebuilding")
	check(app.audio_store.read_world(app.rules_key)==configured,"world and mode spatial settings persisted")
	check(app.save_project(args[3]+"/experiment.zip"),"experiment portable export")
	check(await app.select_game_mode(1) and valid_player(water_player(world),18.0),"horror uses independent range")
	check(app.save_project(args[3]+"/horror.zip"),"horror portable export")
	check(await app.select_game_mode(0) and valid_player(water_player(world),42.0),"return restores world range")
	app.open_audio_panel()
	await settle()
	panel=app.audio_panel
	panel.water_style.select(0)
	panel.water_style.item_selected.emit(0)
	check(water_player(world) is AudioStreamPlayer and not panel.water_range.editable,"can switch to legacy 2D")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(valid_player(water_player(world),42.0) and app.audio_config==configured,"cancel restores spatial mix")
	var wet_data:Dictionary=app.importer.read_path(args[0])
	wet_data.water_level=0.0
	wet_data.rivers=[]
	check(await app.accept_world(wet_data),"partially flooded horizontal plane imports")
	var wet_points:PackedVector3Array=Mixer.water_points(app.current_world)
	var wet_valid:=true
	for p in wet_points:
		var h:float=app.glb_builder.height_at(p.x/100.0+.5,p.z/100.0+.5)
		wet_valid=wet_valid and is_zero_approx(p.y) and is_finite(h) and h<0.0
	check(wet_valid and wet_points.size()>0 and wet_points.size()<625,"partially flooded plane sampled without dry land sources")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1])),"lake world imports")
	world=app.current_world
	points=Mixer.water_points(world)
	var lake_a:float=world.get_node("Water/WaterBody_01").position.y
	var lake_b:float=world.get_node("Water/WaterBody_02").position.y
	var a_count:=0
	var b_count:=0
	for p in points:
		if is_equal_approx(p.y,lake_a): a_count+=1
		if is_equal_approx(p.y,lake_b): b_count+=1
	check(a_count>0 and b_count>0 and lake_a!=lake_b,"both authored lake elevations represented")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[2])),"dry world imports")
	world=app.current_world
	check(Mixer.water_points(world).is_empty(),"dry world has zero water samples")
	check(Mixer.apply(world,Profiles.preset("Spatial riverside")) and water_player(world)==null and world.has_node("Ambience/wind"),"dry world silent for 3D water; other layers audible")
	check(Mixer.apply(world,Profiles.preset("Riverside")) and water_player(world) is AudioStreamPlayer,"2D water remains available even on dry world")
	check(await app.import_studio_world(water_bytes) and app.audio_config==configured and valid_player(water_player(app.current_world),42.0),"reimport recalls spatial settings")
	stop_audio(app.current_world)
	await create_timer(.25).timeout
	print("R35 SPATIAL WATER: ",errors," errors / ",checks," checks")
	quit(errors)
