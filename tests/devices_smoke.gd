extends SceneTree
# Exercise the UI, real planners, portable settings and exported playthrough.
const MODES:=["horror","action","survival","exploration","ridge"]
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func settle()->void:
	for i in 5: await process_frame

func blocked(m:Node,gate:Node3D)->bool:
	var ray:=PhysicsRayQueryParameters3D.create(gate.to_global(Vector3(0,1.3,-1)),gate.to_global(Vector3(0,1.3,1)),1,[m.player.get_rid()])
	return not gate.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func exercise(m:Node,id:String)->void:
	await physics_frame
	var e:RefCounted=m.world_events
	check(e!=null and e.devices!=null and e.devices.items.size()==2,id+" both pairs")
	if e==null or e.devices==null: return
	var d:RefCounted=e.devices
	var gate:Dictionary=d.items[0]
	var lamp:Dictionary=d.items[1]
	check(blocked(m,gate.target) and not lamp.light.visible,id+" gate blocks and lamp off")
	var start:Vector3=m.player.global_position
	for i in [0,1]:
		var obj:Dictionary=d.items[i]
		var point:Vector3=obj.source.global_position+Vector3.UP+obj.source.global_transform.basis.z*1.35
		m.player.global_position=point
		e.tick(.1)
		check(d.focus==i and d.prompt.visible and d.request() and not d.request(),id+" single queued interaction")
		e.pause_devices()
		check(not d.prompt.visible and d.pending==-1,id+" pause cancels")
		e.tick(.1)
		check(not obj.active and d.request(),id+" resume")
		m.player.global_position=start+Vector3.UP*10
		e.tick(.1)
		check(not obj.active and d.focus==-1,id+" out of reach")
		m.player.global_position=point
		e.tick(.1)
		check(d.request(),id+" press E")
		e.tick(.1)
		check(obj.active and e.fired.has(i) and d.consumed,id+" fired")
		if i==0: check(blocked(m,gate.target) and not lamp.active,id+" interlock")
		e.tick(1.3)
		check(d.focus!=i and not blocked(m,gate.target),id+" open passage")
	check(lamp.light.visible and e.fired.size()==2,id+" lit")
	m.restart()
	check(blocked(m,gate.target) and not lamp.light.visible and e.fired.is_empty(),id+" restart")

func editor(app:Node,args:PackedStringArray)->void:
	var catalog=load("res://scripts/world_events.gd")
	var folder:=args[1]
	for kind in catalog.DEVICES:
		for output in catalog.OUTPUTS:
			var pair:Dictionary=catalog.make_device(kind,output,[.5,.4],[.6,.2],315)
			check(catalog.validated([pair])==[pair],"valid pair")
			for bad in [{"angle":360},{"angle":-45},{"angle":4.5},{"angle":NAN},{"angle":"45"},{"target":[.5,.4]},{"target":[-.2,0]},{"source":[]},{"effect":"power"},{"value":1},{"text":"unexpected"}]:
				check(catalog.validated([pair.merged(bad,true)]).is_empty(),"malformed pair")
	app.rules_store.path=folder.path_join("devices.cfg")
	app.asset_choices.path=folder.path_join("devices-assets.cfg")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	app.open_rules_panel()
	var p:Control=app.rules_panel
	for i in MODES.size():
		var id:String=MODES[i]
		p.tabs.current_tab=i
		p.event_buttons[id].pressed.emit()
		var ui:Control=p.event_panel
		ui.generator_button.pressed.emit()
		await settle()
		check(ui.draft.size()==1 and not ui.play_button.disabled and ui.zone_page.visible,id+" automatic placement")
		check(root.get_visible_rect().encloses(ui.get_global_rect()),id+" fits")
		var angle:int=ui.draft[0].angle
		ui.rotate.pressed.emit()
		check(ui.draft[0].angle==(angle+45)%360,id+" turn")
		for n in 7: ui.rotate.pressed.emit()
		var initial:Array=ui.draft[0].target.duplicate()
		ui.zone_map.moving="target"
		ui.place_zone(ui.draft[0].source)
		check(ui.accept_button.disabled and ui.play_button.disabled,id+" overlapping")
		ui.place_zone(initial)
		ui.quick_button.pressed.emit()
		ui.switch_button.pressed.emit()
		check(ui.draft.size()==2 and not ui.play_button.disabled,id+" add switch")
		if i<4:
			ui.accept_button.pressed.emit()
			check(p.draft[id].events.size()==2 and not app.mode_rules[id].has("events"),id+" staged")
		else:
			ui.play_button.pressed.emit()
			for j in 360:
				await process_frame
				if app.game_mode==5 and not app.busy: break
			check(app.game_mode==5 and not app.busy,"direct launch")
	var path:=folder.path_join("devices.hannesworld")
	check(app.save_editable_world(path) and await app.load_editable_world(FileAccess.get_file_as_bytes(path)),"save and reopen")
	check(await app.select_game_mode(0),"return to free play")
	for i in MODES.size():
		var id:String=MODES[i]
		check(await app.select_game_mode(i+1),"start "+id)
		await exercise(app.active_mission(),id)
		check(app.save_project(folder.path_join(id+".zip")),"export "+id)
		check(await app.select_game_mode(0),"return "+id)
		await settle()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var standalone:=args[0]=="standalone"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1024,576)
	var app:Node=load("res://world.scn" if standalone else "res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	if standalone: await exercise(app.get_node(args[1].capitalize()+"Mode"),args[1])
	else: await editor(app,args)
	app.queue_free()
	await create_timer(.4).timeout
	print("R84 DEVICES: %d errors / %d checks"%[errors,checks])
	quit(0 if errors==0 else 1)
