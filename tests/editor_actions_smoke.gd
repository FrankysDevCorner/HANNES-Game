extends SceneTree
# Inspect actual controls and invoke their signals in source and shipped PCK.
var checks:=0
var errors:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,caption:String)->void:
	checks+=1
	if ok: print("PASS ",caption)
	else:
		errors+=1
		push_error(caption)

func settle()->void:
	await process_frame
	await process_frame

func audit(panel:Control,dismiss:Button,commits:Array,secondary:Array,caption:String,exclusions:Array=[])->void:
	for size_requested in [Vector2i(1280,720),Vector2i(1024,576)]:
		root.size=size_requested
		await settle()
		var row:=dismiss.get_parent() as HBoxContainer
		var bounds:=panel.get_global_rect()
		var area:=row.get_global_rect()
		var name:=caption+" @ "+str(size_requested)
		check(row.name=="EditorActions" and row.is_visible_in_tree() and panel.is_ancestor_of(row),name+" shared visible footer")
		check(bounds.encloses(area) and root.get_visible_rect().encloses(area) and bounds.end.y-area.end.y<=25 and area.position.y>bounds.position.y+bounds.size.y*.5,name+" pinned at bottom")
		var last:float=area.position.x
		var good:=true
		var actual:Array=secondary+[dismiss]+commits
		for action in actual:
			var r:Rect2=action.get_global_rect()
			if action.get_parent()!=row or not action.is_visible_in_tree() or not area.encloses(r) or r.position.x<last or r.size.y<36: good=false
			last=r.end.x
		if absf(last-area.end.x)>1: good=false
		check(good,name+" secondary / dismiss / commit order, right-aligned, 36px")
		good=true
		for other in exclusions:
			if other.is_visible_in_tree() and area.intersects(other.get_global_rect()): good=false
		check(good,name+" no overlap with title/body")
	root.size=Vector2i(1280,720)
	await settle()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(1);return
	root.size=Vector2i(1280,720)
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import real Studio terrain")
	if not is_instance_valid(app.current_world):quit(1);return
	var snap:PackedScene=app.snapshot
	var env:Dictionary=app.environment_profile.duplicate(true)
	var audio:Dictionary=app.audio_config.duplicate(true)
	var graphics:Dictionary=app.graphics_config.duplicate(true)
	var rules:Dictionary=app.mode_rules.duplicate(true)
	var mix:Dictionary=app.vegetation_mix.duplicate(true)
	app.open_asset_panel()
	await settle()
	var p:Control=app.asset_panel
	if p.vegetation_mode: p.vegetation_panel.advanced_button.button_pressed=true
	await settle()
	await audit(p,p.close_button,[p.apply_button],[p.vegetation_panel.optimize_button] if p.vegetation_mode else [],"Assets & Vegetation",[p.toolbar,p.dock])
	check(p.close_button.text=="Cancel" and p.apply_button.text=="Apply","world labels")
	p.close_button.pressed.emit()
	await settle()
	check(app.asset_panel==null and app.snapshot==snap and app.vegetation_mix==mix,"Assets & Vegetation Cancel preserves world")
	app.open_map_size_panel()
	await settle()
	p=app.asset_panel
	await audit(p,p.close_button,[p.apply_button],[p.size_panel.reset_button],"Map Size & Height",[p.toolbar,p.dock])
	var width:float=app.world_scale
	p.size_panel.size_input.value=200.0
	p.close_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.asset_panel==null and app.world_scale==width and app.snapshot==snap,"size Cancel discards draft")
	app.open_asset_panel()
	app.asset_panel.browse_button.pressed.emit()
	await settle()
	app.asset_panel.create_pack_button.pressed.emit()
	await settle()
	var pack:Control=app.asset_panel.pack_studio
	await audit(pack,pack.close_button,[pack.install_button],[pack.export_button],"Asset Packs",[pack.tabs,pack.status])
	check(not app.asset_panel.footer.visible and not app.asset_panel.close_button.is_visible_in_tree(),"nested editor hides parent footer")
	pack.close_button.pressed.emit()
	await settle()
	app.asset_panel.browser.back_button.pressed.emit()
	await settle()
	check(app.asset_panel.pack_studio==null and app.asset_panel.footer.visible,"Back restores parent action row")
	app.asset_panel.close_button.pressed.emit()
	await settle()
	app.open_environment_panel()
	await settle()
	p=app.environment_panel
	await audit(p,p.cancel_button,[p.apply_button],[p.reset_button],"Environment",[p.toolbar,p.dock])
	p.change("sun_energy",0.31)
	p.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.environment_panel==null and app.environment_profile==env and app.snapshot==snap,"environment Cancel restores committed profile")
	app.open_audio_panel()
	await settle()
	p=app.audio_panel
	await audit(p,p.cancel_button,[p.apply_button],[p.reset_button],"Audio",[p.message,p.sound_button])
	p.change("master",23)
	p.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.audio_panel==null and app.audio_config==audio,"audio Cancel discards mix")
	app.open_graphics_panel()
	await settle()
	p=app.graphics_panel
	await audit(p,p.cancel_button,[p.apply_button],[p.reset_button],"Graphics")
	p.draft.scale=75
	p.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.graphics_panel==null and app.graphics_config==graphics,"graphics Cancel discards settings")
	app.open_rules_panel()
	await settle()
	p=app.rules_panel
	await audit(p,p.cancel_button,[p.apply_button,p.play_button],[p.reset_button],"Game Modes",[p.tabs,p.message])
	var staged:Dictionary=p.draft.duplicate(true)
	app.open_mode_environment("horror")
	await settle()
	var nested:Control=app.environment_panel
	await audit(nested,nested.cancel_button,[nested.apply_button],[nested.reset_button],"Mode Environment",[nested.toolbar,nested.dock])
	check(nested.apply_button.text=="Use for mode" and not p.visible,"nested mode keeps staging label")
	nested.change("sun_energy",0.31)
	nested.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.environment_panel==null and p.visible and p.draft==staged,"nested Cancel returns to unchanged rules")
	p.cancel_button.pressed.emit()
	await settle()
	check(app.rules_panel==null and app.mode_rules==rules,"mode Cancel preserves settings")
	check(await app.select_game_mode(4),"start Exploration")
	if app.game_mode!=4:quit(1);return
	app.open_rules_panel()
	await settle()
	p=app.rules_panel
	await audit(p,p.cancel_button,[p.play_button],[p.free_play_button],"Active mission chooser",[p.tabs,p.message])
	check(p.cancel_button.text=="Back" and not p.apply_button.visible,"running mission uses Back instead of cancelling a draft")
	p.cancel_button.pressed.emit()
	await settle()
	check(app.rules_panel==null and app.game_mode==4,"Back resumes same mission")
	var mission:Node=app.exploration
	mission.set_map_open(true)
	await settle()
	var rect:Rect2=mission.close_button.get_global_rect()
	var map_bounds:Rect2=mission.map_panel.get_global_rect()
	check(map_bounds.encloses(rect) and rect.position.y>map_bounds.position.y+map_bounds.size.y*.8 and rect.position.x>map_bounds.position.x+map_bounds.size.x*.8,"map Close is bottom right")
	mission.close_button.pressed.emit()
	await settle()
	check(not mission.map_open,"map Close works")
	print("R55 EDITOR ACTIONS: ",errors," errors / ",checks," checks")
	quit(errors)
