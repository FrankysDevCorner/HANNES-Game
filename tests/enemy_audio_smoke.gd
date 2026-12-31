extends SceneTree
# The same gameplay checks also run in an unpacked, independent export.
var errors:=0
var checks:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if ok: print("PASS ",label)
	else:
		errors+=1
		push_error(label)

func settle()->void:
	await process_frame
	await process_frame

func exercise(world:Node)->void:
	var mode:Node=world.get_node("ActionMode")
	var audio:Node=world.get_node("EventAudio")
	mode.set_physics_process(false)
	var player:Node3D=mode.player
	player.set_physics_process(false)
	var state:Dictionary=mode.enemies[0]
	var actor:Node3D=state.node
	var foot:Vector3=mode.positions[0]
	var forward:=Vector3(0,0,1)
	var scene_data:Dictionary=mode.mission.duplicate(true)
	check(mode.senses and is_equal_approx(audio.enemies_gain,.60) and audio.clips.size()==10,"selected mix and embedded clips")
	for i in range(1,mode.enemies.size()): mode.enemies[i].hp=0
	player.position=foot+Vector3.UP+forward*8
	actor.position=foot
	actor.rotation=Vector3.ZERO
	mode.advance(.05,true)
	check(audio.counts.get("zombie_alert")==1 and state.intent=="Chasing","first actual sighting triggers alert")
	for i in 12: mode.advance(.05,true)
	check(audio.counts.get("zombie_alert")==1 and audio.counts.get("zombie_step")==1,"distance-based shuffle without repeated alert")
	check(absf(audio.last_enemy_position.y-foot.y-.15)<.02,"step originates at feet")
	mode.advance(.1,false)
	check(audio.spatial.all(func(v):return not v.playing) and audio.enemy_cooldowns.is_empty(),"pause silences cues")
	mode.advance(.1,true)
	check(audio.counts.get("zombie_alert")==1,"resume is not a new sighting")
	audio.stop_enemies()
	var pos:=player.global_position
	for i in 3: audio.emit_enemy(pos+Vector3.RIGHT,pos,"zombie_step")
	check(audio.spatial.size()==3 and not audio.emit_enemy(pos,pos,"zombie_step"),"no fourth player")
	player.position=actor.position+forward*1.1+Vector3.UP
	var hp:int=mode.health
	mode.advance(.02,true)
	check(state.swing>0 and audio.counts.get("zombie_swing")==1 and mode.health==hp,"attack warning takes priority before contact")
	check(audio.spatial.any(func(v):return v.playing and v.stream==audio.clips.zombie_swing) and audio.spatial.size()==3,"warning preempts a step")
	mode.advance(.1,true)
	check(audio.counts.get("zombie_swing")==1,"one warning per swing")
	for i in mode.enemy_hitpoints: mode.damage_enemy(0)
	check(not audio.spatial.any(func(v):return v.playing and v.stream==audio.clips.zombie_swing),"elimination cancels wind-up sound")
	mode.restart()
	check(audio.spatial.all(func(v):return not v.playing) and audio.enemy_cooldowns.is_empty(),"restart clears the pool")
	actor.position=player.position+Vector3.RIGHT*3
	var initial:int=audio.counts.zombie_step
	for i in 10: audio.tick_enemy(actor,player,.05,0.0)
	audio.tick_enemy(actor,player,.05,15.0)
	check(audio.counts.zombie_step==initial,"no stationary or teleport steps")
	audio.stop_enemies()
	check(not audio.emit_enemy(pos+Vector3.RIGHT*13,pos,"zombie_step") and not audio.emit_enemy(pos,pos,"shot"),"reject distant steps and local events")
	audio.configure_gains(.5,0.0)
	check(not audio.tick_enemy(actor,player,.2,1.1,true,true) and audio.play_event("shot"),"enemy mute leaves local sounds enabled")
	check(mode.mission==scene_data,"audio never mutates the portable mission")
	audio.stop_all()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args[0]=="standalone":
		var world:Node=load("res://world.scn").instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		exercise(world)
		world.queue_free()
	else:
		var app:Node=load("res://main.tscn").instantiate()
		root.add_child(app)
		await settle()
		var base:="user://r70-test-"+str(Time.get_ticks_usec())
		app.audio_store.path=base+"-audio.cfg"
		app.rules_store.path=base+"-rules.cfg"
		app.asset_choices.path=base+"-assets.cfg"
		check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import flat Studio world")
		var original:Dictionary=app.audio_config.duplicate(true)
		app.open_audio_panel()
		await settle()
		var panel:Control=app.audio_panel
		check(panel.test_button.disabled and "Zombie encounter" in panel.test_note.text,"silent mix explains how to activate")
		panel.targets.select(2)
		panel.targets.item_selected.emit(2)
		panel.inherit.button_pressed=false
		panel.presets.select(1)
		panel.presets.item_selected.emit(1)
		check(panel.presets.get_item_text(1)=="Zombie encounter" and not panel.test_button.disabled and panel.draft.world==original.world,"Action mix leaves world unchanged")
		panel.test_button.pressed.emit()
		var demo:Node=panel.test_player
		var camera:=root.get_camera_3d()
		check(demo.counts.zombie_step==1 and camera.to_local(demo.last_enemy_position).x<0,"test starts on the left")
		panel.play_test_cue()
		check(demo.counts.zombie_step==2 and camera.to_local(demo.last_enemy_position).x>0,"second step on the right")
		panel.play_test_cue()
		panel.play_test_cue()
		check(demo.counts.zombie_alert==1 and demo.counts.zombie_swing==1 and app.audio_config==original,"snarl and wind-up audition without committing")
		panel.fields.enemies.value=0
		check(panel.test_player==null and panel.test_timer.is_stopped() and panel.test_button.disabled,"muting stops the test immediately")
		panel.fields.enemies.value=75
		panel.test_button.pressed.emit()
		panel.sound_button.pressed.emit()
		await settle()
		check(panel.test_player==null and panel.sound_dialog_visible(),"sound library isolates playback")
		var dialog:Node=panel.sound_dialog
		var key:="events/zombie_swing"
		dialog.picker.select(dialog.slots.find(key))
		var sample:PackedByteArray=FileAccess.get_file_as_bytes(args[1])
		check(dialog.import_bytes(key,"alternate.wav",sample) and panel.sound_draft.has(key),"replace a single enemy cue")
		panel.close_sound_library()
		await settle()
		panel.test_button.pressed.emit()
		check(panel.test_player.clips.zombie_swing==panel.sound_draft[key].stream,"audition uses staged WAV")
		panel.test_button.pressed.emit()
		panel.sound_button.pressed.emit()
		await settle()
		dialog.restore()
		panel.close_sound_library()
		await settle()
		panel.apply_button.pressed.emit()
		await settle()
		check(app.sound_records.is_empty() and not app.current_world.has_node("EventAudio") and app.audio_config.modes.action.enemies==75,"Apply restores default WAV and keeps Free Play quiet")
		var rules:Dictionary=app.mode_rules.duplicate(true)
		rules.action.senses=true
		check(await app.apply_mode_rules(rules,2),"start with Sight & Sound")
		await physics_frame
		var path:=args[2].path_join("mix.hannesworld")
		check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)),"save and reopen audio override")
		await physics_frame
		check(app.game_mode==2 and app.save_project(args[2].path_join("mix.zip")),"export mission with sounds")
		exercise(app.current_world)
		for suffix in ["-audio.cfg","-rules.cfg","-assets.cfg"]: DirAccess.remove_absolute(base+suffix)
		app.queue_free()
	await create_timer(.35).timeout
	print("R70 ENEMY AUDIO: %d errors / %d checks"%[errors,checks])
	quit(errors)
