extends SceneTree
# Run these same interactions in the editor, web pack and independent export.
var checks:=0
var failures:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func goto_point(m:Node,at:Vector3)->void:
	m.player.global_position=at+Vector3.UP
	m.player.velocity=Vector3.ZERO
	m.radar=0

func exercise(m:Node)->void:
	check(m.ready_ok and m.uplinks.size()==3 and m.veins.size()==4 and m.drones.size()==2,"mode setup")
	m.restart()
	goto_point(m,m.uplinks[0].node.position)
	m.pending_use=true
	m.advance(.05,true,false)
	check(m.linked==0 and m.cells==0,"no free power")
	goto_point(m,m.veins[0].node.position)
	m.advance(.6,true,true)
	check(m.progress>0 and m.cells==0,"mining takes time")
	m.advance(.6,true,false)
	check(m.progress==0,"release cancels mining")
	m.advance(1.2,true,true)
	check(m.cells==1 and not m.veins[0].ore.visible,"harvest one cell")
	m.advance(2,true,true)
	check(m.cells==1,"cannot double harvest")
	var wait_time:float=m.veins[0].regen
	m.advance(20,false,true)
	check(m.veins[0].regen==wait_time,"release mouse pauses mission")
	goto_point(m,Vector3(999,999,999))
	m.pending_emp=true
	m.advance(.05,true,false)
	check(m.cells==1,"no target costs nothing")
	var d:Dictionary=m.drones[0]
	goto_point(m,d.node.position-Vector3.UP*2.35)
	m.pending_emp=true
	m.advance(.05,true,false)
	check(m.cells==0 and d.stun>6 and d.lock==0 and m.pulse.visible,"EMP interrupts lock")
	m.advance(2,true,false)
	check(d.stun>0 and d.lock==0,"stun blocks lock")
	for i in 12: m.advance(1,true,false)
	check(m.veins[0].ore.visible and d.stun==0,"vein and drone recover")
	m.restart()
	goto_point(m,d.node.position-Vector3.UP*2.35)
	d.delay=0.0
	m.advance(.25,true,false)
	check(d.lock>0 and m.health==100,"lock warning before hit")
	m.advance(1.5,true,false)
	check(m.health==80,"drone damage")
	m.health=20
	m.invulnerable=0
	d.delay=0.0
	m.advance(1.7,true,false)
	check(m.outcome=="defeat" and not m.player.enabled,"defeat")
	m.restart()
	check(m.health==100 and m.player.enabled and m.linked==0,"restart")
	for other in m.drones: other.stun=90
	for i in 3:
		goto_point(m,m.veins[i].node.position)
		m.advance(1.2,true,true)
		if i==0 and m.sequence!=null:
			goto_point(m,m.uplinks[2].node.position)
			m.pending_use=true
			m.advance(.1,true,false)
			check(m.linked==0 and m.cells==1,"must follow custom order")
		goto_point(m,m.uplinks[i].node.position)
		m.pending_use=true
		m.advance(.1,true,false)
		check(m.linked==i+1 and m.uplinks[i].online and m.cells==0,"power uplink "+str(i))
	if m.sequence!=null:
		check(m.sequence.kind=="hold" and m.outcome=="playing","return to start")
		goto_point(m,m.positions[0])
		m.advance(10.1,true,false)
	check(m.outcome=="victory" and not m.player.enabled,"victory")
	m.restart()
	check(m.linked==0 and m.cells==0 and not m.uplinks[0].online and m.veins[0].ore.visible,"reset after win")

func editor(app:Node,args:PackedStringArray)->void:
	app.rules_store.path=args[1].path_join("ridge-rules.cfg")
	app.asset_choices.path=args[1].path_join("ridge-assets.cfg")
	app.audio_store.path=args[1].path_join("ridge-audio.cfg")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	app.open_rules_panel()
	var panel:Control=app.rules_panel
	panel.tabs.current_tab=4
	panel.anchor_buttons.ridge.pressed.emit()
	await process_frame
	check(app.anchors_panel.slots.size()==10 and app.anchors_panel.slots.has("veins_4"),"anchor slots")
	app.close_anchors()
	panel.designer_buttons.ridge.pressed.emit()
	app.designer_panel.example.pressed.emit()
	app.designer_panel.use.pressed.emit()
	check(panel.draft.ridge.sequence.size()==5,"stage example")
	check(await app.apply_mode_rules(panel.draft,5),"launch example")
	if not is_instance_valid(app.ridge): return
	var path:=args[1].path_join("ridge.hannesworld")
	check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)) and app.game_mode==5 and app.ridge.sequence!=null,"reload custom world")
	check(app.save_project(args[1].path_join("ridge.zip")),"export mission")
	exercise(app.ridge)
	check(await app.select_game_mode(0) and not is_instance_valid(app.ridge),"back to Free Play")
	var rules:Dictionary=app.mode_rules.duplicate(true)
	rules.ridge.erase("sequence")
	rules.ridge.charge_cost=3
	rules.ridge.drone_count=0
	rules.ridge.uplink_count=1
	check(await app.apply_mode_rules(rules,5) and app.ridge.drones.is_empty(),"peaceful mode")
	var m:Node=app.ridge
	goto_point(m,m.uplinks[0].node.position)
	m.cells=2
	m.pending_use=true
	m.advance(.05,true,false)
	check(m.linked==0 and m.cells==2,"respect cost")
	m.cells=3
	m.pending_use=true
	m.advance(.05,true,false)
	check(m.outcome=="victory" and m.cells==0,"custom cost and station count")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var standalone:=args[0]=="standalone"
	var app:Node=load("res://world.scn" if standalone else "res://main.tscn").instantiate()
	root.add_child(app)
	if standalone:
		await physics_frame
		await physics_frame
		exercise(app.get_node("RidgeMode"))
	else: await editor(app,args)
	app.queue_free()
	await create_timer(.25).timeout
	print("R74 SIGNAL RIDGE: %d errors / %d checks"%[failures,checks])
	quit(0 if failures==0 else 1)
