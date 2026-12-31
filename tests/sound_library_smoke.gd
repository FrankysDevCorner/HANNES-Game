extends SceneTree
# Synthetic PCM fixtures exercise the importer without adding production assets.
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
func sample(value:int,channels:int=1,frames:int=4800) -> PackedByteArray:
	var data:=PackedByteArray()
	data.resize(frames*channels*2)
	for i in frames:
		data.encode_s16(i*channels*2,value if i%2==0 else -value)
		if channels==2: data.encode_s16(i*4+2,1000 if i%2==0 else -1000)
	return data
func valid_clip(clip:AudioStreamWAV,value:int,loop:bool) -> bool:
	return clip!=null and clip.mix_rate==24000 and clip.format==AudioStreamWAV.FORMAT_16_BITS and not clip.stereo and clip.data.decode_s16(0)==value and clip.loop_mode==(AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED) and not clip.resource_path.begins_with("user://") and not clip.resource_path.begins_with("res://hannes_audio/")
func clips(world:Node) -> bool:
	return valid_clip(world.get_node("Ambience/wind").stream,2000,true) and valid_clip(world.get_node("Player/Footsteps").clips.grass[0],3000,false) and valid_clip(world.get_node("EventAudio").clips.shot,4000,false)
func standalone(mode:String) -> void:
	var scene:=load("res://world.scn") as PackedScene
	var world:=scene.instantiate()
	check(clips(world),"all three custom PCM resources embedded")
	world.free()
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await scene_changed
	await settle()
	world=current_scene
	check(clips(world) and world.get_node("Ambience/wind").playing,"independent main scene plays custom ambience")
	var p:=world.get_node("EventAudio")
	if mode=="action": check(world.get_node("ActionMode").shoot() and valid_clip(p.channels.weapon.stream,4000,false),"actual fire triggers embedded clip")
	else: check(p.play_event("shot") and valid_clip(p.channels.weapon.stream,4000,false),"embedded event player")
	world.get_node("Player/Footsteps").play_surface("grass")
	check(world.get_node("Player/Footsteps").clips.grass[0].data.decode_s16(0)==3000,"embedded footstep bank")
	world.get_node("Player").reset_player()
	world.get_node("Ambience/wind").stop()
	await create_timer(.25).timeout
	print("R38 SOUND STANDALONE ",mode,": ",errors," errors / ",checks," checks")
	quit(errors)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="standalone":
		await standalone(args[1]);return
	if args.size()!=3: quit(1);return
	root.size=Vector2i(1280,720)
	var Library=load("res://scripts/sound_library.gd")
	var Mixer=load("res://scripts/audio_mixer.gd")
	var slot_list:Array=Library.slots()
	check(slot_list.size()==29 and slot_list.all(func(id):return Mixer.sample_for_slot(id)!=null),"29 slots all have existing defaults")
	var mono:PackedByteArray=Library.wave_bytes(sample(2000),24000,1)
	var stereo:PackedByteArray=Library.wave_bytes(sample(2000,2),24000,2)
	var parsed:Dictionary=Library.parse("wind","wind.WAV",mono)
	check(not parsed.has("error") and parsed.bytes==mono and valid_clip(parsed.stream,2000,true),"valid canonical mono loop")
	var both:Dictionary=Library.parse("woodland","stereo.wav",stereo)
	check(both.stream.stereo and both.bytes==stereo,"stereo ambience preserved")
	var positional:Dictionary=Library.parse("water_spatial","water.wav",stereo)
	check(valid_clip(positional.stream,1500,true),"positional stereo downmix")
	check(valid_clip(Library.parse("events/shot","shot.wav",stereo).stream,1500,false),"one-shot stereo downmix")
	check(Library.parse("not_a_slot","x.wav",mono).has("error"),"unknown slot")
	check(Library.parse("wind","x.mp3",mono).has("error"),"unaccepted format")
	check(Library.parse("wind","x.wav",mono.slice(0,mono.size()-1)).has("error"),"truncation")
	var bad:=mono.duplicate()
	bad.encode_u16(20,3)
	check(Library.parse("wind","x.wav",bad).has("error"),"float rejected")
	bad=mono.duplicate();bad.encode_u16(34,8)
	check(Library.parse("wind","x.wav",bad).has("error"),"8-bit rejected")
	bad=mono.duplicate();bad.encode_u16(32,5)
	check(Library.parse("wind","x.wav",bad).has("error"),"bad alignment rejected")
	check(Library.parse("wind","x.wav",Library.wave_bytes(sample(100),96000,1)).has("error"),"rate limit")
	check(Library.parse("footsteps/grass_1","x.wav",Library.wave_bytes(sample(100,1,50000),24000,1)).has("error"),"step duration limit")
	check(Library.parse("wind","x.wav",Library.wave_bytes(sample(100,1,40),24000,1)).has("error"),"minimum duration")
	var large:=PackedByteArray();large.resize(Library.MAX_FILE+1)
	check(Library.parse("wind","x.wav",large).has("error"),"size limit")
	var world_bytes:=FileAccess.get_file_as_bytes(args[0])
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	# Native and packaged runs may share Godot's user directory. Keep this
	# test's persistent WAVs and manifest inside its private output folder.
	var test_path:=args[2].path_join("audio-%d-%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()])
	app.audio_store.path=test_path
	check(await app.import_studio_world(world_bytes),"actual Studio world")
	var key:String=app.rules_key
	var original:PackedScene=app.snapshot
	app.open_audio_panel()
	await settle()
	var panel=app.audio_panel
	panel.fields.wind.value=60
	panel.fields.footsteps.value=55
	panel.fields.events.value=65
	check(app.current_world.has_node("Ambience/wind"),"legacy audio preview active")
	panel.sound_button.pressed.emit()
	await settle()
	var dialog=panel.sound_dialog
	check(panel.sound_dialog_visible() and dialog.slots.size()==29 and dialog.size.x<=root.size.x and dialog.size.y<=root.size.y and dialog.position.y>=0 and dialog.position.y+dialog.size.y<=root.size.y and not app.current_world.has_node("Ambience"),"modal fits viewport and isolates audition")
	check(dialog.import_bytes("wind","wind.wav",mono) and panel.sound_draft.has("wind") and app.sound_records.is_empty(),"staged import only")
	check(not dialog.import_bytes("wind","broken.wav",PackedByteArray()) and dialog.records.wind.hash==parsed.hash,"failed import preserves draft")
	dialog.picker.select(dialog.slots.find("wind"))
	dialog.listen()
	check(dialog.audition.playing and dialog.audition.stream.loop_mode==AudioStreamWAV.LOOP_DISABLED and dialog.records.wind.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD,"one-shot preview preserves real loop")
	dialog.restore()
	check(not panel.sound_draft.has("wind") and not dialog.audition.playing,"restore one slot stops audition")
	dialog.import_bytes("wind","wind.wav",mono)
	var foot:PackedByteArray=Library.wave_bytes(sample(3000),24000,1)
	var shot:PackedByteArray=Library.wave_bytes(sample(4000),24000,1)
	dialog.import_bytes("footsteps/grass_1","step.wav",foot)
	dialog.import_bytes("events/shot","shot.wav",shot)
	panel.close_sound_library()
	await settle()
	check(not panel.sound_dialog_visible() and clips(app.current_world),"draft preview uses all three replacements")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.sound_records.is_empty() and app.snapshot==original and app.audio_store.read_sound_manifest(key).is_empty() and not app.current_world.has_node("Ambience"),"cancel restores original state and leaves no persistence")
	app.open_audio_panel()
	await settle()
	panel=app.audio_panel
	panel.fields.wind.value=60
	panel.fields.footsteps.value=55
	panel.fields.events.value=65
	panel.sound_button.pressed.emit()
	await settle()
	dialog=panel.sound_dialog
	dialog.import_bytes("wind","wind.wav",mono)
	dialog.import_bytes("footsteps/grass_1","step.wav",foot)
	dialog.import_bytes("events/shot","shot.wav",shot)
	panel.close_sound_library()
	panel.apply_button.pressed.emit()
	await settle()
	check(app.audio_panel==null and app.sound_records.size()==3 and app.snapshot!=original and clips(app.current_world),"Apply commits new snapshot and live clips")
	var manifest:Dictionary=app.audio_store.read_sound_manifest(key)
	check(manifest.size()==3 and manifest.wind.hash==parsed.hash,"world manifest stored")
	var cache:String=Library.directory(app.audio_store.path)+"/"+parsed.hash+".wav"
	check(FileAccess.get_file_as_bytes(cache)==mono,"canonical file persisted")
	check(app.save_project(args[2]+"/experiment.zip"),"experiment export")
	for mode in [1,2,3,4]:
		check(await app.select_game_mode(mode) and clips(app.current_world),"custom clips shared by mode %d"%mode)
		if mode==2: check(app.save_project(args[2]+"/action.zip"),"action export")
	check(await app.select_game_mode(0),"return to experiment")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1])) and app.sound_records.is_empty(),"separate world does not inherit assets")
	check(await app.import_studio_world(world_bytes) and app.sound_records.size()==3 and clips(app.current_world),"same world reloads all custom assets")
	check(app.audio_store.write_world(key,app.audio_config) and app.audio_store.read_sound_manifest(key)==manifest,"mix-only save preserves manifest")
	check(DirAccess.remove_absolute(cache)==OK,"simulate missing local WAV")
	check(await app.import_studio_world(world_bytes) and app.missing_sounds==1 and not app.sound_records.has("wind") and app.current_world.get_node("Ambience/wind").stream==Mixer.stream_for("wind"),"missing replacement falls back")
	app.open_audio_panel()
	await settle()
	panel=app.audio_panel
	panel.sound_button.pressed.emit()
	await settle()
	dialog=panel.sound_dialog
	check(dialog.import_bytes("wind","wind.wav",mono),"reimport missing slot")
	panel.close_sound_library()
	panel.apply_button.pressed.emit()
	await settle()
	check(app.sound_records.size()==3 and app.missing_sounds==0 and FileAccess.file_exists(cache),"repaired replacement persists")
	app.open_audio_panel()
	await settle()
	panel=app.audio_panel
	panel.sound_button.pressed.emit()
	await settle()
	dialog=panel.sound_dialog
	dialog.picker.select(dialog.slots.find("wind"))
	dialog.restore()
	panel.close_sound_library()
	panel.apply_button.pressed.emit()
	await settle()
	check(app.sound_records.size()==2 and not FileAccess.file_exists(cache) and app.audio_store.read_sound_manifest(key).size()==2,"restore default prunes unused internal copy")
	app.queue_free()
	await settle()
	Library.prune(test_path,ConfigFile.new())
	DirAccess.remove_absolute(Library.directory(test_path))
	DirAccess.remove_absolute(test_path)
	await create_timer(.25).timeout
	print("R38 SOUND LIBRARY: ",errors," errors / ",checks," checks")
	quit(errors)
