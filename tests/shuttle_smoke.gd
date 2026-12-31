extends SceneTree
# One path drives real interactions in the app, Web pack and plain Godot exports.
var checks:=0
var errors:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)

func move_to(m:Node,at:Vector3)->void:
	m.player.global_position=at+Vector3.UP
	m.player.velocity=Vector3.ZERO
	m.radar=0

func restore_network(m:Node)->void:
	for d in m.drones: d.stun=90
	for i in m.uplinks.size():
		move_to(m,m.veins[i].node.position)
		m.advance(1.2,true,true)
		move_to(m,m.uplinks[i].node.position)
		m.pending_use=true
		m.advance(.05,true,false)

func verify(m:Node)->void:
	check(m.ready_ok and m.remaining==10 and not m.extracting and m.pickup.is_empty(),"fresh mission")
	restore_network(m)
	check(m.linked==3 and m.outcome=="playing","uplinks do not end rescue")
	if m.sequence!=null:
		check(not m.extracting and m.sequence.kind=="hold","custom steps precede rescue")
		move_to(m,m.sequence.target)
		m.advance(5.1,true,false)
		check(m.sequence.done(),"last custom step advances")
	check(m.extracting and m.remaining==10 and m.pickup.node.visible,"pickup beacon appears")
	if not m.extracting: return
	var target:Vector3=m.positions[m.mission.extraction]
	check(m.pickup.node.position.is_equal_approx(target) and m.pickup.ship.visible,"shuttle at planned pickup")
	var altitude:float=m.pickup.ship.position.y
	move_to(m,target+Vector3.RIGHT*4)
	m.advance(2,true,false)
	check(m.remaining==10,"outside ring")
	move_to(m,target)
	m.advance(3,true,false)
	check(m.remaining==7 and m.pickup.ship.position.y<altitude,"ship descends as timer runs")
	m.advance(20,false,false)
	check(m.remaining==7,"menu pauses rescue")
	move_to(m,target+Vector3.RIGHT*6)
	m.advance(2,true,false)
	check(m.remaining==7,"leaving preserves time")
	var d:Dictionary=m.drones[0]
	d.stun=0.0
	d.delay=0.0
	d.node.position=target+Vector3.UP*2.35
	move_to(m,target)
	m.advance(.25,true,false)
	check(d.chase and d.lock>0,"drones can lock at pickup")
	m.cells=1
	m.pending_emp=true
	m.advance(.05,true,false)
	check(d.stun>0 and d.lock==0 and m.cells==0,"EMP still available")
	m.advance(6.6,true,false)
	check(m.outcome=="playing","no early finish")
	m.advance(.15,true,false)
	check(m.outcome=="victory" and "EXTRACTED" in m.result.text and not m.player.enabled,"extraction victory")
	var original:Node=m.pickup.node
	m.restart()
	check(not m.extracting and not m.pickup.node.visible and m.remaining==10 and m.linked==0,"restart clears pickup")
	restore_network(m)
	if m.sequence!=null:
		move_to(m,m.sequence.target)
		m.advance(5.1,true,false)
	check(m.pickup.node==original and m.pickup.tag.visible==(not m.at_pickup()),"reuse beacon after retry")
	move_to(m,target)
	m.health=20
	d.stun=0.0
	d.node.position=target+Vector3.UP*2.35
	d.delay=0.0
	m.advance(1.7,true,false)
	check(m.outcome=="defeat","can lose during pickup")
	m.restart()
	check(m.health==100 and m.player.enabled and not m.extracting,"restart after defeat")

func editor(app:Node,args:PackedStringArray)->void:
	app.rules_store.path=args[1].path_join("shuttle-rules.cfg")
	app.asset_choices.path=args[1].path_join("shuttle-assets.cfg")
	app.audio_store.path=args[1].path_join("shuttle-audio.cfg")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	var Rules=load("res://scripts/game_rules.gd")
	for bad in [-5,0,2,7.5,31,"10",true,{}]:
		check(not Rules.validated_mode("ridge",{"rescue_seconds":bad}).has("rescue_seconds"),"ignore invalid wait")
	for seconds in [5,10,15,20,30]:
		check(Rules.validated_mode("ridge",{"rescue_seconds":seconds}).rescue_seconds==seconds,"accept wait")
	app.open_rules_panel()
	var panel:Node=app.rules_panel
	panel.tabs.current_tab=4
	check(panel.ending_picker.selected==0 and not panel.draft.ridge.has("rescue_seconds"),"classic by default")
	panel.ending_picker.item_selected.emit(2)
	check(panel.draft.ridge.rescue_seconds==10 and "10 s" in panel.goal_labels.ridge.text,"ending selector")
	panel.reset_mode()
	check(panel.ending_picker.selected==0 and not panel.draft.ridge.has("rescue_seconds"),"reset")
	panel.ending_picker.item_selected.emit(2)
	panel.anchor_buttons.ridge.pressed.emit()
	var pins:Node=app.anchors_panel
	check(pins.slots.has("extraction") and pins.mission.extraction==0,"start is default pickup")
	check(pins.update_pins({"extraction":[.41,.4]}) and pins.mission.extraction!=0,"pin pickup")
	pins.use.pressed.emit()
	panel.designer_buttons.ridge.pressed.emit()
	var editor_panel:Node=app.designer_panel
	editor_panel.example.pressed.emit()
	check(editor_panel.draft.steps.size()==4 and "pickup" in editor_panel.status.text,"example avoids a duplicate hold")
	var steps:Array=editor_panel.draft.steps.duplicate()
	steps.append("hold:start:5")
	editor_panel.set_steps(steps,4)
	editor_panel.use.pressed.emit()
	check(panel.draft.ridge.sequence.back()=="hold:start:5" and "pinned" in panel.goal_labels.ridge.text,"last step and pickup")
	check(await app.apply_mode_rules(panel.draft,5),"launch")
	if not is_instance_valid(app.ridge): return
	var path:=args[1].path_join("shuttle.hannesworld")
	check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)) and app.ridge.mission.extraction!=0,"save and reopen pickup")
	check(app.save_project(args[1].path_join("shuttle.zip")),"export mission")
	app.open_rules_panel()
	check(app.rules_panel.ending_picker.disabled and app.rules_panel.ending_picker.selected==2,"read-only ending")
	app.close_rules_panel()
	verify(app.ridge)
	check(await app.select_game_mode(0),"leave mission")
	app.open_rules_panel()
	panel=app.rules_panel
	panel.tabs.current_tab=4
	panel.ending_picker.item_selected.emit(0)
	check(not panel.draft.ridge.has("rescue_seconds") and not panel.draft.ridge.get("anchors",{}).has("extraction") and panel.draft.ridge.has("sequence"),"disable removes pickup only")
	app.close_rules_panel()
	check(app.mode_rules.ridge.has("rescue_seconds"),"cancel retains saved ending")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var standalone:=args[0]=="standalone"
	var app:Node=load("res://world.scn" if standalone else "res://main.tscn").instantiate()
	root.add_child(app)
	if standalone:
		await physics_frame
		await physics_frame
		verify(app.get_node("RidgeMode"))
	else: await editor(app,args)
	app.queue_free()
	await create_timer(.3).timeout
	print("R75 SHUTTLE: %d errors / %d checks"%[errors,checks])
	quit(0 if errors==0 else 1)
