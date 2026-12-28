extends SceneTree
## R36: actual footstep resources, controls, grounded movement, surfaces and export.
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
func stepper(world:Node) -> Node:
	return world.get_node_or_null("Player/Footsteps")
func complete_bank(bank:Dictionary) -> bool:
	if bank.size()!=4: return false
	for surface in ["grass","gravel","wood","hard"]:
		if not bank.has(surface) or bank[surface].size()!=3: return false
		for sample in bank[surface]:
			if not sample is AudioStreamWAV or sample.stereo or sample.format!=AudioStreamWAV.FORMAT_16_BITS or sample.mix_rate!=24000 or sample.data.size()!=15360 or sample.loop_mode!=AudioStreamWAV.LOOP_DISABLED or sample.resource_path.begins_with("res://hannes_audio/"): return false
	return true
func gain_matches(p:Node,master:int,volume:int) -> bool:
	return p is AudioStreamPlayer and not p.autoplay and complete_bank(p.clips) and is_equal_approx(db_to_linear(p.volume_db),float(master*volume)/10000.0)
func standalone(mode:String) -> void:
	var scene:=load("res://world.scn") as PackedScene
	var world:=scene.instantiate()
	var p:=stepper(world)
	var volume:=55 if mode=="experiment" else 25
	check(gain_matches(p,80,volume),"embedded one-shot bank and selected mode gain")
	check(world.get_meta("footstep_roads",PackedVector3Array()).size()>0,"authored road geometry embedded")
	check(p.get_script().resource_path=="res://scripts/footstep_player.gd" and FileAccess.file_exists("res://scripts/footstep_player.gd"),"standalone stepper script included")
	world.free()
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await scene_changed
	world=current_scene
	await physics_frame
	await physics_frame
	p=stepper(world)
	check(gain_matches(p,80,volume) and not p.playing,"real main scene starts without phantom steps")
	var walker:CharacterBody3D=world.get_node("Player")
	p.advance(walker,1.7,true,true,false)
	check(p.playing and p.steps_emitted==1 and p.last_surface in ["grass","gravel","wood","hard"],"portable native event triggers one-shot")
	check(walker.enabled if mode=="experiment" else world.get_node("HorrorMode").ready_ok,"selected mode starts")
	walker.reset_player()
	check(not p.playing and p.accumulated==0,"reset stops one-shot and stride")
	await create_timer(.25).timeout
	print("R36 FOOTSTEPS STANDALONE ",mode,": ",errors," errors / ",checks," checks")
	quit(errors)
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="standalone":
		await standalone(args[1]);return
	if args.size()!=3: quit(1);return
	root.size=Vector2i(1280,720)
	var Profiles=load("res://scripts/audio_profiles.gd")
	var Mixer=load("res://scripts/audio_mixer.gd")
	var Steps=load("res://scripts/footstep_player.gd")
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.audio_store.path="user://r36-audio-test.cfg"
	if FileAccess.file_exists(app.audio_store.path): DirAccess.remove_absolute(app.audio_store.path)
	var legacy:Dictionary=Profiles.BASE.merged(Profiles.WATER_DEFAULTS,true)
	legacy.woodland=67
	legacy.water_spatial=true
	legacy.water_range=55
	var cfg:=ConfigFile.new()
	cfg.set_value("world_legacy_v2","version",2)
	cfg.set_value("world_legacy_v2","mixes",{"world":legacy,"modes":{"horror":legacy}})
	cfg.set_value("presets","version",2)
	cfg.set_value("presets","items",{"R35 Forest":legacy})
	check(cfg.save(app.audio_store.path)==OK,"legacy v2 config fixture")
	var migrated:Dictionary=app.audio_store.read_world("legacy_v2")
	check(migrated.world.woodland==67 and migrated.world.water_spatial and migrated.world.water_range==55 and migrated.world.footsteps==0,"legacy world migrated without new sound")
	check(migrated.modes.horror==migrated.world and app.audio_store.read_presets()["R35 Forest"]==migrated.world,"legacy mode and preset retained")
	check(Profiles.validated({"footsteps":-1}).footsteps==0 and Profiles.validated({"footsteps":100.5}).footsteps==0 and Profiles.validated({"footsteps":100}).footsteps==100,"bounded step volume")
	check(Profiles.preset("Silence").footsteps==0 and Profiles.preset("Woodland").footsteps==60,"silence and built-in presets")
	var bank:Dictionary=Mixer.footstep_bank()
	check(complete_bank(bank) and Mixer.footstep_bank()==bank,"12 valid pathless cached mono one-shots")
	var hashes:Array[String]=[]
	for surface in bank:
		for clip in bank[surface]:
			hashes.append(clip.data.hex_encode().sha256_text())
			var peak:=0
			for i in range(0,clip.data.size(),2): peak=maxi(peak,absi(clip.data.decode_s16(i)))
			check(peak>1500 and peak<15000 and clip.data.decode_u16(0)==0 and clip.data.decode_u16(clip.data.size()-2)==0,"bounded faded "+surface+" one-shot")
	check(hashes.size()==12 and hashes.all(func(h):return hashes.count(h)==1),"12 distinct samples")
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(bytes),"real Studio world loaded")
	var world:Node3D=app.current_world
	var walker:CharacterBody3D=world.get_node("Player")
	var original:PackedScene=app.snapshot
	check(gain_matches(stepper(world),80,60) and not stepper(world).playing and app.audio_config.world.footsteps==60,"new world enables footsteps without idle sound")
	var roads:PackedVector3Array=world.get_meta("footstep_roads",PackedVector3Array())
	check(roads.size()>2 and roads.size()%2==0 and roads[0].y==3.0,"authored metre-width road segments")
	var center:=Vector2(roads[0].x,roads[0].z)
	check(Steps.road_at(center,roads) and not Steps.road_at(Vector2(49,49),roads),"road versus non-road classification")
	var test_road:=PackedVector3Array([Vector3(-10,2,0),Vector3(10,2,0)])
	check(Steps.road_at(Vector2(0,1.99),test_road) and not Steps.road_at(Vector2(0,2.01),test_road),"exact travel width, no shoulder expansion")
	var terrain:Node=world.get_node("Terrain").get_child(0).get_node("Ground")
	var bridge:Node=world.get_node("Bridges").get_child(0)
	var building:Node=world.get_node("Buildings").get_child(0)
	check(Steps.classify(world,terrain,Vector3(center.x,0,center.y))=="gravel" and Steps.classify(world,terrain,Vector3(49,0,49))=="grass","terrain uses roads and natural fallback")
	check(bridge.get_meta("bridge_type")=="concrete" and Steps.classify(world,bridge,Vector3(center.x,0,center.y))=="hard","actual concrete bridge overrides underlying ground")
	check(Steps.classify(world,building,Vector3.ZERO)=="hard","building is hard surface")
	bridge.set_meta("bridge_type","timber")
	check(Steps.classify(world,bridge,Vector3.ZERO)=="wood","timber bridge uses wood surface")
	bridge.set_meta("bridge_type","concrete")
	building.set_meta("footstep_surface","wood")
	check(Steps.classify(world,building,Vector3.ZERO)=="wood","optional authored semantic override")
	building.remove_meta("footstep_surface")
	app.open_audio_panel()
	await settle()
	var panel:Control=app.audio_panel
	check(panel.fields.has("footsteps") and panel.fields.footsteps.editable and panel.get_global_rect().encloses(panel.fields.footsteps.get_global_rect()),"footstep fader fits Audio Studio")
	panel.fields.footsteps.value=55
	check(gain_matches(stepper(world),80,55) and not stepper(world).playing and app.snapshot==original,"preview prepares one player without moving or repacking")
	panel.fields.master.value=0
	check(stepper(world)==null,"master zero removes footstep player")
	panel.fields.master.value=80
	check(gain_matches(stepper(world),80,55),"restored master")
	panel.targets.select(1)
	panel.targets.item_selected.emit(1)
	check(panel.is_inherited() and not panel.fields.footsteps.editable,"mode inherits step gain")
	panel.inherit.button_pressed=false
	panel.fields.footsteps.value=25
	check(panel.draft.world.footsteps==55 and panel.draft.modes.horror.footsteps==25 and gain_matches(stepper(world),80,25),"mode independent draft")
	panel.preset_name.text="Quiet steps"
	panel.save_preset_button.pressed.emit()
	check(app.audio_store.read_presets()["Quiet steps"].footsteps==25,"named footstep preset persists")
	var configured:Dictionary=panel.draft.duplicate(true)
	panel.apply_button.pressed.emit()
	await settle()
	check(app.audio_config==configured and gain_matches(stepper(world),80,55) and app.current_world==world,"apply world mix without terrain rebuild")
	check(app.audio_store.read_world(app.rules_key)==configured,"world and mode values persist")
	var p:Node=stepper(world)
	walker.set_physics_process(false)
	# Deterministic stride checks use the same event handler as real movement.
	p.advance(walker,.8,true,true,false)
	check(p.steps_emitted==0,"sub-stride travel makes no step")
	p.advance(walker,.86,true,true,false)
	check(p.steps_emitted==1 and p.playing,"walking stride emits precisely one step")
	p.advance(walker,1.7,false,true,false)
	p.advance(walker,1.7,true,false,false)
	p.advance(walker,0.0,true,true,false)
	p.advance(walker,10.0,true,true,false)
	check(p.steps_emitted==1 and p.accumulated==0,"airborne, no intent, wall and teleport suppress steps")
	p.advance(walker,1.7,true,true,true)
	check(p.steps_emitted==1,"sprinting uses longer stride")
	p.advance(walker,.51,true,true,true)
	check(p.steps_emitted==2,"sprinting stride triggers")
	p.play_surface("wood")
	var first:int=p.last_indices.wood
	p.play_surface("wood")
	check(p.last_indices.wood!=first and p.last_surface=="wood" and p.stream in bank.wood,"sample variety and surface selection")
	walker.reset_player()
	check(not p.playing and p.accumulated==0,"reset stops active step and clears stride")
	# Drive the actual movement implementation on the imported mesh.
	# Pick a point of the real road and settle the capsule using real physics.
	var bounds:AABB=app.glb_builder.bounds
	var rpoint:=Vector2.ZERO
	var tangent:=Vector2.ZERO
	var h:=NAN
	# Find an interior, gentle point using the actual GLB footprint.
	for i in range(2,roads.size()-2,2):
		var a:=Vector2(roads[i].x,roads[i].z)
		var b:=Vector2(roads[i+1].x,roads[i+1].z)
		var mid:=(a+b)*.5
		var uv:=mid/Vector2(bounds.size.x,bounds.size.z)+Vector2(.5,.5)
		if uv.x<.1 or uv.x>.9 or uv.y<.15 or uv.y>.85: continue
		var hit:Dictionary=app.glb_builder.hit_at(uv.x,uv.y)
		if hit.is_empty() or hit.normal.y<.94: continue
		rpoint=mid
		tangent=(b-a).normalized()
		h=hit.position.y
		break
	check(is_finite(h),"valid gentle road physics fixture")
	if not is_finite(h): quit(1);return
	walker.global_position=Vector3(rpoint.x,h+1.03,rpoint.y)
	walker.velocity=Vector3.ZERO
	walker.enabled=true
	for i in 12:
		await physics_frame
		walker.move_player(1.0/60,Vector3.ZERO,false,false)
	check(walker.is_on_floor() and p.floor_surface(walker)=="gravel","actual floor contact at authored road")
	var before:Vector3=walker.global_position
	var count:int=p.steps_emitted
	for i in 28:
		await physics_frame
		walker.move_player(1.0/60,Vector3(tangent.x,0,tangent.y),false,false)
	check(walker.global_position.distance_to(before)>1.65 and p.steps_emitted>count,"real move_and_slide movement triggers step")
	walker.enabled=false
	check(not p.playing and p.accumulated==0,"pausing player stops step audio")
	walker.set_physics_process(true)
	app.play(false)
	check(app.save_project(args[2]+"/experiment.zip"),"experiment portable export")
	check(await app.select_game_mode(1) and gain_matches(stepper(world),80,25),"horror selects step volume")
	check(app.save_project(args[2]+"/horror.zip"),"horror portable export")
	check(await app.select_game_mode(0) and gain_matches(stepper(world),80,55),"return restores world volume")
	app.open_audio_panel()
	await settle()
	panel=app.audio_panel
	panel.fields.footsteps.value=0
	check(stepper(world)==null,"zero step level creates no player")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(gain_matches(stepper(world),80,55) and app.audio_config==configured,"cancel restores step mix")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1])) and gain_matches(stepper(app.current_world),80,60),"separate world uses initial footstep mix")
	check(await app.import_studio_world(bytes) and app.audio_config==configured and gain_matches(stepper(app.current_world),80,55),"reimport restores prior mix")
	Mixer.stop_all(app.current_world)
	await create_timer(.25).timeout
	print("R36 FOOTSTEPS: ",errors," errors / ",checks," checks")
	quit(errors)
