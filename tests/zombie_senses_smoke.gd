extends SceneTree
# Runs in Game and again in a freshly exported Action project.
var errors:=0
var checks:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if ok: print("PASS ",label)
	else:
		errors+=1
		push_error(label)

func place(mode:Node,point:Vector3)->void:
	mode.player.global_position=point+Vector3.UP
	mode.player.velocity=Vector3.ZERO

func start(mode:Node,origin:Vector3,offset:Vector3)->Dictionary:
	mode.restart()
	for i in range(1,mode.enemies.size()):
		var other:Dictionary=mode.enemies[i]
		other.hp=0
		other.node.hide()
		other.area.collision_layer=0
	var state:Dictionary=mode.enemies[0]
	state.node.position=origin
	state.node.rotation=Vector3.ZERO
	place(mode,origin+offset)
	return state

func gameplay(mode:Node)->void:
	mode.set_physics_process(false)
	mode.player.set_physics_process(false)
	var home:Vector3=mode.positions[0]
	var forward:=Vector3(0,0,1)
	check(mode.senses and mode.mission.rules.senses and mode.enemies.size()>=2,"encounter loads Sight & Sound")
	place(mode,home+Vector3(38,0,38))
	var original:Vector3=mode.enemies[0].node.position
	for i in 35: mode.advance(.05,true)
	check(mode.enemies[0].intent=="Patrolling" and original.distance_to(mode.enemies[0].node.position)>.35,"distant player leaves a moving patrol")
	check(mode.navigation.total_extensions==0,"no speculative terrain extension during patrol")
	mode.restart()
	mode.enemies[0].node.position=home+Vector3.RIGHT*8
	mode.enemies[1].node.position=home+Vector3.RIGHT*43
	place(mode,home)
	mode.eyes.look_at(mode.eyes.global_position+forward)
	mode.loaded=0
	check(not mode.shoot() and mode.enemies[0].intent=="Patrolling","empty trigger makes no gunshot")
	mode.loaded=1
	check(mode.shoot() and mode.enemies[0].intent=="Investigating" and mode.enemies[1].intent=="Patrolling","a shot alerts only enemies in hearing range")
	var z:=start(mode,home,-forward*10)
	mode.advance(.05,true)
	check(z.intent=="Patrolling","no eyes in the back of the head")
	place(mode,home+forward*10)
	mode.advance(.2,true)
	check(z.intent=="Chasing" and z.node.position.z>home.z,"line of sight starts pursuit")
	var last:Vector3=z.mark
	place(mode,home+forward*28)
	mode.advance(.2,true)
	check(z.intent=="Tracking" and z.mark==last,"leaving sight range also stops live updates")
	place(mode,home+forward*10)
	mode.advance(.2,true)
	var wall:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(10,4,.3)
	wall.add_child(shape)
	mode.get_parent().add_child(wall)
	wall.position=home+Vector3(0,1.5,4)
	await physics_frame
	await physics_frame
	place(mode,home+Vector3(2,0,10))
	mode.advance(.2,true)
	check(z.intent=="Tracking" and z.mark==last,"solid cover breaks sight and preserves the old position")
	mode.eyes.look_at(mode.eyes.global_position+Vector3.RIGHT)
	check(mode.shoot() and z.intent=="Investigating" and z.mark.distance_to(last)>1.5,"shot through cover gives away the shooter's position")
	var heard:Vector3=z.mark
	var memory:float=z.memory
	place(mode,home-Vector3(0,0,27))
	mode.advance(1.0,false)
	check(z.memory==memory and z.mark==heard,"pausing freezes memory")
	wall.queue_free()
	await physics_frame
	await physics_frame
	var searched:=false
	var trace:=true
	for i in 260:
		mode.advance(.05,true)
		if z.intent=="Searching":
			searched=true
			break
		if z.mark!=heard: trace=false
	check(searched and trace and z.node.position.distance_to(heard)<1.0,"reaches the sound, never the hidden player's new position")
	for i in 80: mode.advance(.05,true)
	check(z.intent=="Patrolling","unsuccessful search returns to patrol")
	z=start(mode,home,-forward*9)
	for i in 25:
		await physics_frame
		mode.player.move_player(.016,Vector3.ZERO,false,false)
	check(mode.player.is_on_floor(),"walker grounded for acoustic test")
	mode.player.move_player(.016,Vector3.RIGHT,false,false)
	mode.advance(.05,true)
	check(z.intent=="Patrolling","walking nine metres behind stays quiet")
	mode.step_timer=0
	await physics_frame
	mode.player.move_player(.016,Vector3.RIGHT,true,false)
	mode.advance(.05,true)
	check(z.intent=="Investigating","sprinting at the same distance alerts an enemy")
	mode.player.move_player(.016,Vector3.ZERO,false,false)
	z=start(mode,home,forward*1.1)
	mode.advance(.05,true)
	check(z.swing>0 and z.animation.current_animation=="ZombieAttack" and mode.health==mode.health_limit and "Dodge!" in mode.direction_label.text,"visible wind-up before damage")
	var windup:float=z.swing
	mode.advance(1.0,false)
	check(z.swing==windup and z.animation.speed_scale==0.0,"pause also freezes the attack animation")
	place(mode,home+Vector3.RIGHT)
	mode.advance(.51,true)
	check(mode.health==mode.health_limit and z.attack_cd>0,"sidestep within reach avoids a committed swing")
	z=start(mode,home,forward*1.1)
	mode.advance(.05,true)
	place(mode,home+forward*2.5)
	mode.advance(.51,true)
	check(mode.health==mode.health_limit,"backing away avoids a hit")
	z=start(mode,home,forward*1.1)
	mode.advance(.05,true)
	mode.advance(.51,true)
	mode.advance(.1,true)
	check(mode.health==mode.health_limit-mode.contact_damage and z.attack_cd>0,"staying in reach causes one hit")
	z=start(mode,home,forward*1.1)
	mode.advance(.05,true)
	var cover:=StaticBody3D.new()
	var collider:=CollisionShape3D.new()
	collider.shape=BoxShape3D.new()
	collider.shape.size=Vector3(2,2,.08)
	cover.add_child(collider)
	mode.get_parent().add_child(cover)
	cover.position=home+Vector3(0,1,.55)
	await physics_frame
	await physics_frame
	mode.advance(.51,true)
	check(mode.health==mode.health_limit and z.attack_cd>0,"new cover between wind-up and strike prevents damage")
	cover.queue_free()
	await physics_frame
	await physics_frame
	z=start(mode,home,forward*1.1)
	mode.advance(.05,true)
	for i in mode.enemy_hitpoints: mode.damage_enemy(0)
	mode.advance(.55,true)
	check(mode.health==mode.health_limit and not z.node.visible,"elimination cancels wind-up")
	mode.restart()
	check(z.intent=="Patrolling" and z.swing==0 and z.memory==0 and z.animation.speed_scale==1.0 and mode.loaded==mode.MAGAZINE,"restart clears all perceptions and pending attacks")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args[0]=="standalone":
		var world:Node=load("res://world.scn").instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		await gameplay(world.get_node("ActionMode"))
		print("R69 EXPORTED SENSES: %d errors / %d checks"%[errors,checks])
		# Let pending audio playback release its stream before engine shutdown.
		world.queue_free()
		await create_timer(0.65).timeout
		quit(errors)
		return
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	var prefix:="user://r69-"+str(Time.get_ticks_usec())
	app.rules_store.path=prefix+".cfg"
	app.asset_choices.path=prefix+"-assets.cfg"
	await process_frame
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import flat Studio world")
	app.open_rules_panel()
	var panel:Control=app.rules_panel
	panel.tabs.current_tab=1
	await process_frame
	await process_frame
	check(panel.behavior.selected==0 and not app.mode_rules.action.has("senses") and panel.tabs.get_global_rect().encloses(panel.behavior.get_global_rect()),"classic control visible, old rule shape intact")
	panel.behavior.item_selected.emit(1)
	check(panel.draft.action.senses and not app.mode_rules.action.has("senses") and panel.play_button.text=="Apply & Play","editor changes staged only")
	panel.reset_button.pressed.emit()
	check(panel.behavior.selected==0 and panel.apply_button.disabled and not panel.draft.action.has("senses"),"reset clears the optional rule")
	panel.behavior.item_selected.emit(1)
	panel.play_button.pressed.emit()
	for i in 180:
		if app.game_mode==2 and not app.busy: break
		await physics_frame
	check(app.game_mode==2 and app.rules_store.read(app.rules_key).action.senses,"Apply & Play persists the new behavior")
	app.open_rules_panel()
	check(app.rules_panel.behavior.disabled and app.rules_panel.behavior.selected==1,"running mission shows read-only behavior")
	app.request_editor_close()
	await process_frame
	await gameplay(app.action)
	var path:=args[1].path_join("tracking.hannesworld")
	check(app.save_editable_world(path),"save editable world")
	check(await app.load_editable_world(FileAccess.get_file_as_bytes(path)) and app.game_mode==2 and app.action.senses,"world reopens with its own rule")
	check(app.save_project(args[1].path_join("tracking.zip")),"export independent project")
	DirAccess.remove_absolute(app.rules_store.path)
	DirAccess.remove_absolute(app.asset_choices.path)
	print("R69 SENSES: %d errors / %d checks"%[errors,checks])
	quit(errors)
