extends SceneTree
# R34: actual editor controls, PCM data, loop state, persistence and portable scene.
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
func press(app:Node,key:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	app._input(event)
	await settle()
func mix_matches(world:Node,mix:Dictionary) -> bool:
	var group:=world.get_node_or_null("Ambience")
	var sum:=0.0
	for id in ["wind","woodland","water","rain","night","unease"]: sum+=float(mix[id])/100.0
	var count:=0
	for id in ["wind","woodland","water","rain","night","unease"]:
		var gain:=float(mix.master)/100.0*float(mix[id])/100.0/maxf(1.0,sum)
		var player:=group.get_node_or_null(id) as AudioStreamPlayer if group!=null else null
		if gain<=0:
			if player!=null: return false
		else:
			count+=1
			if player==null or not player.autoplay or not is_equal_approx(db_to_linear(player.volume_db),gain) or not valid_stream(player.stream): return false
	return (group==null and count==0) or (group!=null and group.get_child_count()==count)
func valid_stream(stream:AudioStream) -> bool:
	if not stream is AudioStreamWAV: return false
	return stream.format==AudioStreamWAV.FORMAT_16_BITS and stream.stereo and stream.mix_rate==24000 and stream.data.size()>360000 and stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and stream.loop_begin==0 and stream.loop_end==stream.data.size()/4 and not stream.resource_path.begins_with("res://hannes_audio/")
func active(world:Node) -> bool:
	var group:=world.get_node_or_null("Ambience")
	if group==null: return false
	for player in group.get_children():
		if not player.playing: return false
	return group.get_child_count()>0
func expected_mix(mode:String) -> Dictionary:
	var base:={"master":80,"wind":0,"woodland":0,"water":0,"rain":0,"night":0,"unease":0}
	match mode:
		"experiment": base.merge({"master":70,"wind":32,"woodland":68},true)
		"horror": base.merge({"master":55,"wind":30,"night":28,"unease":85},true)
		"action": base.merge({"master":80,"wind":25,"rain":82},true)
		"survival": base.merge({"master":80,"wind":0},true)
		"exploration": base.merge({"master":80,"wind":25,"woodland":24,"water":78},true)
	return base
func standalone(mode:String) -> void:
	var scene:=load("res://world.scn") as PackedScene
	var world:=scene.instantiate()
	check(mix_matches(world,expected_mix(mode)),"mode's audio and gain resources embedded before ready")
	check(not world.has_node("AudioStudio") and world.find_children("*","Control",true,false).is_empty(),"no authoring controls")
	world.free()
	# Exercise the exported project's actual configured main scene, not a
	# hand-built fixture. Stop audio gracefully before exiting the dummy driver.
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await scene_changed
	world=current_scene
	await physics_frame
	await physics_frame
	check(mix_matches(world,expected_mix(mode)),"main scene startup retains audio")
	check((not world.has_node("Ambience")) if mode=="survival" else active(world),"loop playback or intentional silence")
	if mode=="experiment":
		check(world.get_node("Player").enabled,"Experiment starts")
	else:
		var names:Dictionary={"horror":"HorrorMode","action":"ActionMode","survival":"SurvivalMode","exploration":"ExplorationMode"}
		check(world.get_node(names[mode]).ready_ok,"mission independently starts")
	# Let the audio backend finish stopping playback before quit.
	if world.has_node("Ambience"):
		for player in world.get_node("Ambience").get_children(): player.stop()
	await create_timer(.25).timeout
	print("R34 AUDIO STANDALONE ",mode,": ",errors," errors / ",checks," checks")
	quit(errors)
func pick(panel:Control,mix:Dictionary) -> bool:
	for i in range(1,panel.presets.item_count):
		if panel.presets.get_item_metadata(i)==mix:
			panel.presets.select(i)
			panel.presets.item_selected.emit(i)
			return true
	return false
func target(panel:Control,i:int) -> void:
	panel.targets.select(i)
	panel.targets.item_selected.emit(i)
func override(panel:Control,i:int,mix:Dictionary) -> bool:
	target(panel,i)
	if panel.is_inherited(): panel.inherit.button_pressed=false
	return pick(panel,mix)
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="standalone":
		await standalone(args[1]);return
	if args.size()!=3: quit(1);return
	root.size=Vector2i(1280,720)
	var Profiles=load("res://scripts/audio_profiles.gd")
	var Mixer=load("res://scripts/audio_mixer.gd")
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.audio_store.path="user://r34-audio-test.cfg"
	if FileAccess.file_exists(app.audio_store.path): DirAccess.remove_absolute(app.audio_store.path)
	var fallback:Dictionary=Profiles.defaults()
	check(Profiles.validated({"master":NAN,"wind":-1,"rain":25.5,"night":101})==fallback.world,"bounded malformed volume values")
	check(Profiles.validated_config({"world":{},"modes":{"unknown":fallback.world,"action":{"wind":55}}})==fallback,"malformed override rejected")
	var hashes:Array[String]=[]
	for id in Profiles.LAYERS:
		var stream:AudioStreamWAV=Mixer.stream_for(id)
		check(valid_stream(stream),"PCM stereo loop and pathless resource "+id)
		if stream==null: quit(1);return
		var bytes:PackedByteArray=stream.data
		hashes.append(bytes.hex_encode().sha256_text())
		check(bytes!=PackedByteArray() and stream.get_length()>4 and Mixer.stream_for(id)==stream,"bounded cached sound "+id)
	check(hashes.all(func(hash): return hashes.count(hash)==1),"all six audio resources differ")
	var sum:=0.0
	var all:Dictionary=fallback.world.duplicate(true)
	for id in Profiles.BASE: all[id]=100
	for gain in Mixer.gains(all).values(): sum+=gain
	check(is_equal_approx(sum,1.0),"bounded total mixer gain with six active layers")
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(bytes),"world loads")
	if not is_instance_valid(app.current_world): quit(1);return
	var world:Node3D=app.current_world
	var key:String=app.rules_key
	var original:PackedScene=app.snapshot
	var terrain:Node=world.get_node("Terrain")
	var old_env:Environment=world.get_node("Environment").environment
	var rules:Dictionary=app.mode_rules.duplicate(true)
	check(app.audio_config==Profiles.starter() and mix_matches(world,Profiles.starter().world) and not world.has_node("Ambience"),"new world has only footsteps")
	app.tools_button.pressed.emit()
	check(app.audio_button.is_visible_in_tree() and app.navigation.visible,"Audio in Edit World")
	await press(app,KEY_F5)
	var panel:Control=app.audio_panel
	check(panel!=null and panel.fields.size()==10 and panel.targets.item_count==6 and not app.navigation.visible and not world.get_node("Player").enabled,"F5 opens editor, gameplay paused")
	var rect:Rect2=panel.get_global_rect()
	check(root.get_visible_rect().encloses(rect),"editor fits logical viewport")
	for id in panel.fields:
		check(rect.encloses(panel.fields[id].get_global_rect()) and rect.encloses(panel.values[id].get_global_rect()),"fader geometry "+id)
	check(pick(panel,Profiles.preset("Woodland")) and mix_matches(world,Profiles.preset("Woodland")),"preset previews multiple real streams")
	var wind:AudioStreamPlayer=world.get_node("Ambience/wind")
	panel.fields.master.value=70
	check(world.get_node("Ambience/wind")==wind and mix_matches(world,panel.selected_mix()),"volume change reuses playing audio node")
	check(app.snapshot==original and app.audio_config==Profiles.starter() and world.get_node("Environment").environment==old_env,"preview isolated from scene snapshot and lighting")
	panel.preview_button.pressed.emit()
	check(not world.has_node("Ambience") and not panel.preview_on,"stop preview immediately silences")
	panel.preview_button.pressed.emit()
	check(panel.preview_on and mix_matches(world,panel.selected_mix()),"restart preview")
	target(panel,2)
	check(panel.is_inherited() and not panel.fields.wind.editable and mix_matches(world,panel.draft.world),"all modes initially inherit staged world")
	check(override(panel,2,Profiles.preset("Rainy day")) and mix_matches(world,Profiles.preset("Rainy day")),"mode override previews independently")
	panel.inherit.button_pressed=true
	check(panel.is_inherited() and mix_matches(world,panel.draft.world),"inherit toggle reverts to current world draft")
	check(not app.save_project(args[1]+"/draft.zip") and not await app.select_game_mode(2),"draft blocks mode/export")
	app.open_environment_panel()
	check(app.environment_panel==null,"other editors blocked")
	await press(app,KEY_ESCAPE)
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	check(app.audio_panel==null and app.audio_config==Profiles.starter() and mix_matches(world,Profiles.starter().world) and app.snapshot==original,"Escape discards all preview and restores original")
	app.open_audio_panel()
	await settle()
	panel=app.audio_panel
	check(pick(panel,Profiles.preset("Woodland")),"select world preset")
	panel.fields.master.value=70
	check(override(panel,1,Profiles.preset("Uneasy forest")),"custom horror mood")
	panel.fields.master.value=55
	var horror_mix:Dictionary=panel.selected_mix()
	panel.preset_name.text="Franky Night"
	panel.save_preset_button.pressed.emit()
	check(app.audio_store.read_presets().get("Franky Night")==horror_mix,"save named preset")
	check(override(panel,2,Profiles.preset("Rainy day")),"action rain")
	check(override(panel,3,Profiles.preset("Silence")) and not world.has_node("Ambience"),"silence preset creates no players")
	check(override(panel,4,Profiles.preset("Riverside")),"exploration stream")
	target(panel,1)
	check(panel.selected_mix()==horror_mix,"all target drafts preserved")
	var configured:Dictionary=panel.draft.duplicate(true)
	panel.apply_button.pressed.emit()
	await settle()
	check(app.audio_panel==null and app.audio_config==configured and app.audio_store.read_world(key)==configured,"Apply saves all world and mode mixes")
	check(app.current_world==world and world.get_node("Terrain")==terrain and app.snapshot!=original and app.mode_rules==rules and world.get_node("Environment").environment==old_env,"no geometry, atmosphere or rule changes")
	var committed:PackedScene=app.snapshot
	var clone:=committed.instantiate()
	check(mix_matches(clone,expected_mix("experiment")),"Experiment snapshot embeds world mix")
	clone.free()
	check(app.save_project(args[1]+"/experiment.zip"),"Experiment export")
	var modes:=["horror","action","survival","exploration"]
	for i in 4:
		var id:String=modes[i]
		check(await app.select_game_mode(i+1) and mix_matches(world,expected_mix(id)),"selected audio on "+id)
		check(not world.has_node("Ambience") if id=="survival" else active(world),"active loop or silence "+id)
		check(app.save_project(args[1]+"/"+id+".zip"),"export "+id)
		check(app.snapshot==committed and app.current_world==world,"mode does not mutate base snapshot "+id)
	check(await app.select_game_mode(0) and mix_matches(world,expected_mix("experiment")),"mode-to-mode and back restores world sound")
	check(app.audio_store.delete_preset("Franky Night") and app.audio_config.modes.horror==horror_mix,"saved mixes are independent of preset deletion")
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,app.anchor_transforms,app.vegetation_mix,app.render_settings,"wasteland") and app.audio_config==configured and mix_matches(app.current_world,configured.world),"asset rebuild retains mix")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[2])) and app.audio_config==Profiles.starter(),"different world has separate mix")
	check(await app.import_studio_world(bytes) and app.audio_config==configured and mix_matches(app.current_world,configured.world),"same world recalls audio")
	var same:PackedScene=app.snapshot
	app.open_audio_panel()
	await settle()
	panel=app.audio_panel
	target(panel,2)
	panel.reset_button.pressed.emit()
	check(panel.is_inherited() and panel.draft.modes.horror==horror_mix,"reset only selected mode")
	panel.apply_button.pressed.emit()
	await settle()
	check(app.snapshot==same and not app.audio_config.modes.has("action"),"mode-only save avoids repack")
	check(await app.select_game_mode(2) and mix_matches(app.current_world,configured.world),"inheritance plays saved world mix")
	check(await app.select_game_mode(0),"return to Experiment")
	if app.current_world.has_node("Ambience"):
		for player in app.current_world.get_node("Ambience").get_children(): player.stop()
	await create_timer(.25).timeout
	print("R34 AUDIO STUDIO: ",errors," errors / ",checks," checks")
	quit(errors)
