extends SceneTree
# Native and Web-PCK integration checks; copied unchanged to exported projects.
var errors:=0
var checks:=0
const IDS:=["landing","shot","reload","pickup","objective","failure","zombie","zombie_step","zombie_alert","zombie_swing"]
const MODES:=["experiment","horror","action","survival","exploration"]
func _initialize() -> void: call_deferred("run")
func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)
func settle() -> void:
	await process_frame
	await process_frame
func audio(world:Node) -> Node:
	return world.get_node_or_null("EventAudio")
func count(p:Node,id:String) -> int:
	return int(p.counts.get(id,0))
func gain(p:Node,master:int,events:int,enemies:int) -> bool:
	return p!=null and is_equal_approx(p.events_gain,float(master*events)/10000.0) and is_equal_approx(p.enemies_gain,float(master*enemies)/10000.0)
func valid_bank(bank:Dictionary) -> bool:
	if bank.size()!=IDS.size(): return false
	for id in IDS:
		var clip:Variant=bank.get(id)
		if not clip is AudioStreamWAV or clip.stereo or clip.format!=AudioStreamWAV.FORMAT_16_BITS or clip.mix_rate!=24000 or clip.loop_mode!=AudioStreamWAV.LOOP_DISABLED or clip.resource_path.begins_with("res://hannes_audio/") or clip.get_length()<.15 or clip.get_length()>2.0: return false
	return true

func teleport(player:CharacterBody3D,foot:Vector3) -> void:
	player.global_position=foot+Vector3.UP*1.1
	player.velocity=Vector3.ZERO

func standalone(mode:String) -> void:
	var scene:=load("res://world.scn") as PackedScene
	var world:=scene.instantiate()
	var p:=audio(world)
	var local:=50 if mode=="horror" else (70 if mode=="action" else 65)
	var enemy:=80 if mode=="horror" else (60 if mode=="action" else 40)
	check(gain(p,80,local,enemy) and valid_bank(p.clips),"embedded PCM and selected gains")
	check(p.get_child_count()==0 and p.get_script().resource_path=="res://scripts/event_audio.gd","runtime nodes not packed; standalone script")
	world.free()
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await scene_changed
	world=current_scene
	await physics_frame
	await physics_frame
	p=audio(world)
	var walker:CharacterBody3D=world.get_node("Player")
	check(gain(p,80,local,enemy) and p.counts.is_empty() and p.spatial.is_empty(),"fresh independent main scene starts quietly")
	if mode=="experiment":
		walker.play_game_event("landing")
		check(count(p,"landing")==1 and p.channels.movement.playing,"portable walker emits landing")
	elif mode=="horror":
		var h:=world.get_node("HorrorMode")
		teleport(walker,h.positions[h.mission.relay])
		h.interact()
		check(h.ready_ok and h.relay_active and count(p,"objective")==1,"actual standalone relay hook")
	elif mode=="action":
		var a:=world.get_node("ActionMode")
		check(a.ready_ok and a.shoot() and count(p,"shot")==1,"actual standalone fire hook")
	elif mode=="survival":
		var s:=world.get_node("SurvivalMode")
		teleport(walker,s.pickups[0].node.global_position)
		check(s.ready_ok and s.interact() and count(p,"pickup")==1,"actual standalone pickup hook")
	else:
		var e:=world.get_node("ExplorationMode")
		teleport(walker,e.sites[0].node.global_position)
		check(e.ready_ok and e.record_nearby() and count(p,"objective")==1,"actual standalone survey hook")
	check(p.emit_enemy(walker.global_position+Vector3(3,0,0),walker.global_position) and p.spatial[0].playing and p.spatial[0].is_class("AudioStreamPlayer3D"),"independent positional playback")
	walker.reset_player()
	check(p.channels.values().all(func(v):return not v.playing) and p.spatial.all(func(v):return not v.playing),"reset stops all one-shots")
	await create_timer(.25).timeout
	print("R37 EVENT STANDALONE ",mode,": ",errors," errors / ",checks," checks")
	quit(errors)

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
	app.audio_store.path="user://r37-audio-test.cfg"
	if FileAccess.file_exists(app.audio_store.path): DirAccess.remove_absolute(app.audio_store.path)
	var legacy:Dictionary=Profiles.BASE.merged(Profiles.WATER_DEFAULTS,true).merged(Profiles.FOOTSTEP_DEFAULTS,true)
	legacy.footsteps=63
	legacy.master=71
	legacy.wind=35
	var cfg:=ConfigFile.new()
	cfg.set_value("world_legacy_v3","version",3)
	cfg.set_value("world_legacy_v3","mixes",{"world":legacy,"modes":{"horror":legacy}})
	cfg.set_value("presets","version",3)
	cfg.set_value("presets","items",{"R36 Steps":legacy})
	check(cfg.save(app.audio_store.path)==OK,"v3 migration fixture")
	var migrated:Dictionary=app.audio_store.read_world("legacy_v3")
	check(migrated.world==legacy.merged(Profiles.EVENT_DEFAULTS,true) and migrated.modes.horror==migrated.world,"v3 world and mode preserve all old values")
	check(app.audio_store.read_presets()["R36 Steps"]==migrated.world,"v3 named preset migrated")
	check(Profiles.validated({"events":-3,"enemies":NAN}).events==0 and Profiles.validated({"events":-3,"enemies":NAN}).enemies==0,"invalid values rejected")
	check(Profiles.validated({"events":100,"enemies":42}).events==100 and Profiles.validated({"events":100,"enemies":42}).enemies==42,"bounded integral values")
	check(Profiles.preset("Silence").events==0 and Profiles.preset("Silence").enemies==0 and Profiles.preset("Woodland").events==60 and Profiles.preset("Woodland").enemies==50,"silent and enabled presets")
	var bank:Dictionary=Mixer.event_bank()
	check(valid_bank(bank) and Mixer.event_bank()==bank,"ten cached PCM clips")
	var hashes:Dictionary={}
	for id in bank:
		var clip:AudioStreamWAV=bank[id]
		var peak:=0
		for i in range(0,clip.data.size(),2): peak=maxi(peak,absi(clip.data.decode_s16(i)))
		hashes[clip.data.hex_encode().sha256_text()]=true
		check(peak>1500 and peak<15000 and clip.data.decode_u16(0)==0 and clip.data.decode_u16(clip.data.size()-2)==0,"faded peak-bounded "+id)
	check(hashes.size()==10,"all event samples differ")
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(bytes),"actual Studio GLB world")
	var world:Node3D=app.current_world
	var walker:CharacterBody3D=world.get_node("Player")
	check(audio(world)==null and app.audio_config.world.events==0 and app.audio_config.world.enemies==0,"quiet default has no event component")
	check(app.save_project(args[2]+"/silent.zip"),"silent export")
	var original:PackedScene=app.snapshot
	app.open_audio_panel()
	await settle()
	var panel:Control=app.audio_panel
	check(panel.fields.has("events") and panel.fields.has("enemies") and panel.fields.events.editable and panel.fields.enemies.editable,"separate editable faders")
	for id in ["events","enemies"]:
		check(panel.get_global_rect().encloses(panel.fields[id].get_global_rect()) and panel.get_global_rect().encloses(panel.values[id].get_global_rect()),"fader geometry "+id)
	panel.fields.events.value=65
	panel.fields.enemies.value=40
	var p:=audio(world)
	check(gain(p,80,65,40) and p.get_child_count()==0 and app.snapshot==original,"preview configures without phantom playback or repack")
	panel.fields.master.value=0
	check(audio(world)==null,"master zero frees optional component")
	panel.fields.master.value=80
	p=audio(world)
	panel.fields.enemies.value=0
	check(gain(p,80,65,0) and not p.emit_enemy(Vector3.ZERO,Vector3.ZERO),"independent enemy mute")
	panel.fields.events.value=0
	check(audio(world)==null,"both event faders zero remove component")
	panel.fields.enemies.value=40
	p=audio(world)
	check(gain(p,80,0,40) and not p.play_event("shot"),"independent gameplay mute")
	panel.fields.events.value=65
	panel.targets.select(1)
	panel.targets.item_selected.emit(1)
	check(panel.is_inherited() and not panel.fields.events.editable and not panel.fields.enemies.editable,"mode initially inherits")
	panel.inherit.button_pressed=false
	panel.fields.events.value=50
	panel.fields.enemies.value=80
	check(gain(p,80,50,80) and panel.draft.world.events==65,"independent mode override")
	panel.preset_name.text="R37 Horror"
	panel.save_preset_button.pressed.emit()
	check(app.audio_store.read_presets()["R37 Horror"].enemies==80,"named preset preserves enemy gain")
	panel.targets.select(2)
	panel.targets.item_selected.emit(2)
	panel.inherit.button_pressed=false
	panel.fields.events.value=70
	panel.fields.enemies.value=60
	var configured:Dictionary=panel.draft.duplicate(true)
	panel.apply_button.pressed.emit()
	await settle()
	p=audio(world)
	check(app.audio_config==configured and gain(p,80,65,40) and app.current_world==world,"transaction commits world and modes without terrain rebuild")
	check(p.play_event("landing") and p.play_event("shot") and p.play_event("pickup") and p.channels.size()==3,"bounded local channels")
	check(p.play_event("reload") and p.play_event("objective") and p.channels.size()==3 and p.channels.weapon.stream==p.clips.reload,"reuse local voices")
	check(not p.play_event("unknown") and not p.play_event("zombie"),"invalid or wrong-channel event rejected")
	var pos:=walker.global_position
	check(not p.emit_enemy(pos+Vector3(30,0,0),pos) and p.spatial.is_empty(),"distance rejection before player allocation")
	for offset in [2,3,4]:
		check(p.emit_enemy(pos+Vector3(offset,0,0),pos),"positional sound "+str(offset))
	check(p.spatial.size()==3 and not p.emit_enemy(pos+Vector3(5,0,0),pos),"three voice limit")
	check(p.spatial[2].global_position.is_equal_approx(pos+Vector3(4,0,0)) and p.spatial[2].max_distance==24.0,"actual world position and attenuation range")
	walker.reset_player()
	check(p.channels.values().all(func(v):return not v.playing) and p.spatial.all(func(v):return not v.playing) and p.enemy_cooldowns.is_empty(),"reset stops events and clears cooldowns")
	# Actual physics landing on imported terrain, not a synthetic event call.
	walker.set_physics_process(false)
	walker.enabled=true
	for i in 36:
		await physics_frame
		walker.move_player(1.0/60,Vector3.ZERO,false,false)
	check(walker.is_on_floor(),"walker settles on real terrain")
	var landed:=count(p,"landing")
	await physics_frame
	walker.move_player(1.0/60,Vector3.ZERO,false,true)
	for i in 90:
		await physics_frame
		walker.move_player(1.0/60,Vector3.ZERO,false,false)
	check(walker.is_on_floor() and count(p,"landing")==landed+1,"real jump triggers exactly one impact")
	for i in 12:
		await physics_frame
		walker.move_player(1.0/60,Vector3.ZERO,false,false)
	check(count(p,"landing")==landed+1,"no repeated landing while grounded")
	walker.set_physics_process(true)
	app.play(false)
	check(app.save_project(args[2]+"/experiment.zip"),"enabled Experiment export")
	# Horror: real mode dispatch, actual spatial source, pauses, battery, relay/extraction.
	check(await app.select_game_mode(1) and gain(audio(world),80,50,80),"horror uses configured gains")
	var h:Node=app.horror
	p=audio(world)
	h.enemy.global_position=walker.global_position+Vector3(7,-1,0)
	var enemy_before:int=p.enemy_emissions
	for i in 5: h.advance(.6,true)
	check(p.enemy_emissions==enemy_before+1 and p.last_enemy_position.is_equal_approx(h.enemy.global_position+Vector3.UP),"horror real AI emits intermittent spatial sound")
	h.advance(.6,true)
	check(p.enemy_emissions==enemy_before+1,"cooldown prevents continuous growls")
	h.advance(.1,false)
	check(p.spatial.all(func(v):return not v.playing) and p.enemy_cooldowns.is_empty(),"horror pause stops enemy voices")
	var pick:=count(p,"pickup")
	h.charge=.1
	teleport(walker,h.positions[h.mission.batteries[0]])
	h.advance(.01,true)
	check(count(p,"pickup")==pick+1 and not h.batteries[0].visible,"actual battery collected sound")
	h.advance(.01,true)
	check(count(p,"pickup")==pick+1,"no duplicate pickup")
	h.restart()
	var obj:=count(p,"objective")
	teleport(walker,h.positions[h.mission.relay])
	h.interact()
	check(h.relay_active and count(p,"objective")==obj+1,"relay milestone sound")
	h.interact()
	check(count(p,"objective")==obj+1,"duplicate relay ignored")
	teleport(walker,h.positions[0])
	h.interact()
	check(h.outcome=="escaped" and count(p,"objective")==obj+2,"horror success sound")
	h.restart()
	var fail:=count(p,"failure")
	h.finish("caught")
	check(h.outcome=="caught" and count(p,"failure")==fail+1,"distinct failure feedback")
	check(app.save_project(args[2]+"/horror.zip"),"enabled Horror export")
	check(await app.select_game_mode(0),"return from horror")
	check(await app.select_game_mode(2) and gain(audio(world),80,70,60),"action uses different gains")
	var a:Node=app.action
	p=audio(world)
	var shots:=count(p,"shot")
	check(a.shoot() and count(p,"shot")==shots+1 and not a.shoot() and count(p,"shot")==shots+1,"shot only actual discharge; cooldown silent")
	var reloads:=count(p,"reload")
	check(a.begin_reload() and count(p,"reload")==reloads+1 and not a.begin_reload() and count(p,"reload")==reloads+1,"actual reload start; rejected commands silent")
	a.complete_reload()
	a.loaded=0
	a.reserve=0
	a.cooldown=0
	check(not a.shoot() and not a.begin_reload() and count(p,"shot")==shots+1 and count(p,"reload")==reloads+1,"empty weapon silent")
	var supplies:Array=a.supplies.filter(func(s):return s.kind=="ammo")
	pick=count(p,"pickup")
	teleport(walker,supplies[0].node.global_position)
	a.advance(.01,true)
	check(not supplies[0].node.visible and count(p,"pickup")==pick+1,"actual ammo collection")
	a.restart()
	a.enemies[0].node.global_position=walker.global_position+Vector3(7,-1,0)
	enemy_before=p.enemy_emissions
	for i in 5: a.advance(.6,true)
	check(p.enemy_emissions>enemy_before and p.spatial.size()<=3,"action live enemies use bounded positional pool")
	a.advance(.1,false)
	check(p.spatial.all(func(v):return not v.playing),"action pause stops enemy voices")
	obj=count(p,"objective")
	for i in a.enemies.size():
		while a.enemies[i].hp>0: a.damage_enemy(i)
	check(a.outcome=="victory" and count(p,"objective")==obj+1,"actual final enemy triggers completion")
	check(app.save_project(args[2]+"/action.zip"),"enabled Action export")
	check(await app.select_game_mode(0),"return from action")
	check(await app.select_game_mode(3) and gain(audio(world),80,65,40),"survival inherits events")
	var s:Node=app.survival
	p=audio(world)
	pick=count(p,"pickup")
	teleport(walker,s.pickups[0].node.global_position)
	check(s.interact() and count(p,"pickup")==pick+1,"actual survival supply")
	obj=count(p,"objective")
	s.wood_stock=s.wood_required
	teleport(walker,s.camp.global_position)
	check(s.interact() and s.fire_lit and count(p,"objective")==obj+1,"signal fire audio")
	check(not s.interact() and count(p,"objective")==obj+1,"no repeated fire cue")
	s.elapsed=s.duration
	s.advance(.01,true)
	check(s.outcome=="victory" and count(p,"objective")==obj+2,"survival victory cue")
	check(app.save_project(args[2]+"/survival.zip"),"enabled Survival export")
	check(await app.select_game_mode(0),"return from survival")
	check(await app.select_game_mode(4) and gain(audio(world),80,65,40),"exploration inherits events")
	var e:Node=app.exploration
	p=audio(world)
	obj=count(p,"objective")
	teleport(walker,e.sites[0].node.global_position)
	check(e.record_nearby() and count(p,"objective")==obj+1 and not e.record_nearby(),"actual survey and duplicate rejection")
	for i in range(1,e.sites.size()):
		teleport(walker,e.sites[i].node.global_position)
		e.record_nearby()
	check(e.complete and count(p,"objective")==obj+e.sites.size(),"all survey progress events")
	check(app.save_project(args[2]+"/exploration.zip"),"enabled Exploration export")
	check(await app.select_game_mode(0),"return from exploration")
	app.open_audio_panel()
	await settle()
	panel=app.audio_panel
	panel.fields.events.value=0
	panel.fields.enemies.value=0
	check(audio(world)==null,"draft mute actually removes component")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.audio_config==configured and gain(audio(world),80,65,40),"Cancel restores committed gains")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1])) and audio(app.current_world)==null,"new world independently silent")
	check(await app.import_studio_world(bytes) and app.audio_config==configured and gain(audio(app.current_world),80,65,40),"reimport restores prior mix")
	Mixer.stop_all(app.current_world)
	await create_timer(.25).timeout
	print("R37 EVENT AUDIO: ",errors," errors / ",checks," checks")
	quit(errors)
