extends SceneTree
# Real editor controls, transaction boundaries and viewport geometry.
var checks:=0
var errors:=0
func check(ok: bool,caption: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",caption)
func _initialize() -> void: call_deferred("run")
func settle() -> void:
	await process_frame
	await process_frame
func fits(controls: Array,bounds: Rect2,caption: String) -> void:
	var seen:Array[Rect2]=[]
	var good:=true
	for item in controls:
		if not item.is_visible_in_tree(): continue
		var r:Rect2=item.get_global_rect()
		if not bounds.encloses(r): good=false;print("OUTSIDE ",item.name," ",r," / ",bounds)
		for previous in seen:
			if r.intersects(previous): good=false;print("OVERLAP ",item.name," ",r," / ",previous)
		seen.append(r)
	check(good,caption)
func shot(name: String) -> void:
	var dir:=OS.get_environment("HANNES_UI_SCREENSHOTS")
	if not dir.is_empty():
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		if im!=null: im.save_png(dir+"/"+name+".png")
func run() -> void:
	root.size=Vector2i(1280,720)
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3: quit(1);return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	check(app.navigation==null,"no launcher or navigation before importing world")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import controlled vegetation")
	await settle()
	var world:Node3D=app.current_world
	var snap:PackedScene=app.snapshot
	var defaults:Dictionary=app.mode_rules.duplicate(true)
	var nav:Array=[app.resume_button,app.rules_button,app.map_size_button,app.tools_button,app.graphics_button]
	var tools:Array=[app.asset_button,app.environment_button,app.audio_button]
	check(app.navigation.visible and nav.all(func(n): return n.is_visible_in_tree()),"all five direct actions visible")
	fits(nav,root.get_visible_rect(),"navigation fits viewport without overlap")
	check(app.resume_button.text=="Play" and app.game_mode==0,"clear Free Play start")
	check(not app.world_tools.visible and not app.hint.visible,"no redundant tool list or persistent hints at launch")
	await shot("menu")
	app.tools_button.pressed.emit()
	await settle()
	check(app.world_tools.visible and tools.all(func(n):return n.is_visible_in_tree()),"world editing entries are grouped")
	fits(tools,root.get_visible_rect(),"all edit entries fit")
	check(not app.world_tools.get_global_rect().intersects(app.navigation.get_global_rect()),"tools do not cover the main actions")
	await shot("tools")
	var escape:=InputEventKey.new()
	escape.pressed=true
	escape.keycode=KEY_ESCAPE
	app._input(escape)
	await settle()
	check(not app.world_tools.visible and app.tools_button.has_focus() and app.navigation.visible,"escape dismisses one layer and restores focus")
	app.tools_button.pressed.emit()
	await settle()
	var outside:=InputEventMouseButton.new()
	outside.button_index=MOUSE_BUTTON_LEFT
	outside.pressed=true
	outside.position=Vector2(790,480)
	app._input(outside)
	check(not app.world_tools.visible and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED,"outside click dismisses without playing")
	app.tools_button.pressed.emit()
	await settle()
	app.environment_button.pressed.emit()
	await settle()
	check(app.environment_panel!=null and not app.world_tools.visible,"environment owns focus after world menu")
	app._input(escape)
	await settle()
	check(app.environment_panel==null and app.navigation.visible and app.tools_button.has_focus(),"Escape returns from Environment")
	app.tools_button.pressed.emit()
	await settle()
	app.audio_button.pressed.emit()
	await settle()
	check(app.audio_panel!=null and not app.world_tools.visible,"audio opens from the same world menu")
	app._input(escape)
	await settle()
	check(app.audio_panel==null and app.navigation.visible and app.tools_button.has_focus(),"Escape returns from Audio")
	app.rules_button.pressed.emit()
	await settle()
	var rules:Control=app.rules_panel
	check(rules!=null and not app.navigation.visible and not world.get_node("Player").enabled,"rules lock gameplay and hide navigation")
	check(rules.tabs.get_tab_count()==5,"all five rules pages remain available")
	fits([rules.reset_button,rules.cancel_button,rules.apply_button,rules.play_button],rules.get_global_rect(),"rules footer fits")
	await shot("rules")
	rules.cancel_button.pressed.emit()
	await settle()
	check(app.navigation.visible and app.rules_panel==null and app.mode_rules==defaults and app.snapshot==snap,"cancel returns without changes")
	app.tools_button.pressed.emit()
	await settle()
	app.asset_button.pressed.emit()
	await settle()
	var editor:Control=app.asset_panel
	check(editor!=null and editor.dock.visible and not app.navigation.visible,"Assets & Vegetation opens via navigation")
	fits([editor.anchors_button,editor.vegetation_button,editor.overview_button,editor.focus_button],editor.toolbar.get_global_rect(),"world toolbar fits")
	fits([editor.close_button,editor.apply_button],editor.footer.get_global_rect(),"world footer fits")
	check(root.get_visible_rect().encloses(editor.dock.get_global_rect()),"inspector fits complete viewport")
	check(not editor.toolbar.get_global_rect().intersects(editor.dock.get_global_rect()) and not editor.footer.get_global_rect().intersects(editor.dock.get_global_rect()),"inspector separates from toolbar/footer")
	check(not app.save_project("user://r31-unresolved.zip"),"export refuses unapplied world draft")
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true
	editor._unhandled_input(mouse)
	var before_yaw:float=editor.yaw
	var motion:=InputEventMouseMotion.new()
	motion.relative=Vector2(35,12)
	editor._unhandled_input(motion)
	check(editor.orbiting and not editor.panning and not is_equal_approx(before_yaw,editor.yaw),"left drag orbits like Studio")
	mouse.pressed=false
	editor._input(mouse)
	check(not editor.orbiting,"left mouse release stops orbit")
	mouse.button_index=MOUSE_BUTTON_RIGHT
	mouse.pressed=true
	editor._unhandled_input(mouse)
	var before_target:Vector3=editor.target
	editor._unhandled_input(motion)
	check(editor.panning and not editor.orbiting and not editor.target.is_equal_approx(before_target),"right drag pans like Studio")
	mouse.pressed=false
	editor._input(mouse)
	check(not editor.panning,"right mouse release stops pan")
	mouse.button_index=MOUSE_BUTTON_MIDDLE
	mouse.pressed=true
	editor._unhandled_input(mouse)
	check(editor.panning,"middle drag remains optional pan gesture")
	mouse.pressed=false
	editor._input(mouse)
	mouse.button_index=MOUSE_BUTTON_WHEEL_UP
	mouse.pressed=true
	var before_distance:float=editor.distance
	editor._unhandled_input(mouse)
	check(editor.distance<before_distance,"wheel zoom unchanged")
	editor.overview()

	if editor.forest_available:
		editor.vegetation_button.pressed.emit()
		await settle()
		check(editor.vegetation_panel.visible and editor.profile_picker.visible==not editor.vegetation_mix.has(str(editor.vegetation_panel.selected)),"legacy forest only visible when needed")
		check(editor.dock.get_global_rect().encloses(editor.vegetation_panel.get_global_rect()),"vegetation inspector fits dock")
		editor.vegetation_panel.toggle_mix(true)
		await settle()
		check(editor.vegetation_panel.recipe_scroll.size.y>=60,"density and spacing table remains scrollable")
		await shot("vegetation")
	editor.browse_button.pressed.emit()
	await settle()
	editor.create_pack_button.pressed.emit()
	await settle()
	var pack:Control=editor.pack_studio
	check(pack!=null and not editor.dock.visible and not editor.toolbar.visible and not editor.marker_layer.visible,"pack studio prevents underlying controls")
	check(root.get_visible_rect().encloses(pack.get_global_rect()),"pack studio fits viewport")
	await shot("packs")
	pack.close_button.pressed.emit()
	await settle()
	editor.browser.back_button.pressed.emit()
	await settle()
	check(editor.pack_studio==null and editor.dock.visible and editor.toolbar.visible and not app.navigation.visible,"back returns to Assets & Vegetation")
	editor.close_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.asset_panel==null and app.navigation.visible and app.snapshot==snap and app.current_world==world,"cancel world draft returns to same world")
	app.tools_button.pressed.emit()
	await settle()
	app.asset_button.pressed.emit()
	app.asset_panel.browse_button.pressed.emit()
	await settle()
	app.asset_panel.create_pack_button.pressed.emit()
	await settle()
	check(app.asset_panel!=null and app.asset_panel.pack_studio!=null,"create a pack from the asset editor")
	app.asset_panel.pack_studio.close_button.pressed.emit()
	await settle()
	app.asset_panel.browser.back_button.pressed.emit()
	await settle()
	app.asset_panel.close_button.pressed.emit()
	await settle()
	check(app.asset_panel==null and app.navigation.visible,"asset pack back/cancel path")
	# Unified chooser signals follow confirmation path; direct planner API remains intact.
	app.rules_button.pressed.emit()
	app.rules_panel.tabs.current_tab=1
	app.rules_panel.play_button.pressed.emit()
	for i in range(240):
		await process_frame
		if app.game_mode==2: break
	check(app.game_mode==2 and app.action!=null,"mode chooser starts Action FPS")
	await settle()
	check(app.navigation.visible and app.resume_button.text=="Resume" and not app.tools_button.visible and not app.world_tools.visible and not app.map_size_button.visible and not app.asset_button.visible and app.rules_button.visible and not app.environment_button.visible and not app.audio_button.visible,"mission menu only offers relevant controls")
	var action:Node3D=app.action
	app.rules_button.pressed.emit()
	app.rules_panel.free_play_button.pressed.emit()
	await settle()
	check(app.mode_confirmation.visible and app.rules_panel.tabs.current_tab==1 and app.action==action and app.pending_mode==0,"mission change asks before discarding progress")
	app.mode_confirmation.get_cancel_button().pressed.emit()
	await settle()
	check(app.game_mode==2 and app.pending_mode==-1 and app.action==action,"cancel preserves current mission")
	app.rules_panel.free_play_button.pressed.emit()
	await settle()
	app.mode_confirmation.get_ok_button().pressed.emit()
	await settle()
	check(app.game_mode==0 and app.navigation.visible and app.action==null and app.snapshot==snap,"confirm returns to Experiment without changing saved world")
	check(await app.select_game_mode(4),"start Exploration")
	app.exploration.set_map_open(true)
	await settle()
	check(not app.navigation.visible and not world.get_node("Player").enabled,"map exclusively owns UI")
	app.exploration.set_map_open(false)
	await settle()
	check(app.navigation.visible and world.get_node("Player").enabled,"map closes back to navigation")
	await app.select_game_mode(0)
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1])),"second world imported")
	await settle()
	app.tools_button.pressed.emit()
	await settle()
	app.asset_button.pressed.emit()
	await settle()
	check(app.asset_panel.dock.visible and app.asset_panel.browse_button.is_visible_in_tree() and not app.asset_panel.create_pack_button.is_visible_in_tree(),"pack access in second world regardless of anchors")
	app.asset_panel.select_anchor(0)
	await settle()
	check(app.asset_panel.content.visible and app.asset_panel.dock.get_global_rect().encloses(app.asset_panel.content.get_global_rect()),"selected anchor inspector fits")
	await shot("world")
	app.asset_panel.close_button.pressed.emit()
	await settle()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[2])),"import world without anchors or vegetation")
	await settle()
	app.tools_button.pressed.emit()
	await settle()
	app.asset_button.pressed.emit()
	await settle()
	check(is_instance_valid(app.asset_panel) and app.asset_panel.anchors.is_empty() and not app.asset_panel.forest_available and app.asset_panel.dock.visible and app.asset_panel.pack_picker.visible,"empty-anchor world still exposes asset pack selection")
	if not is_instance_valid(app.asset_panel): quit(1);return
	app.asset_panel.browse_button.pressed.emit()
	await settle()
	app.asset_panel.create_pack_button.pressed.emit()
	await settle()
	check(app.asset_panel.pack_studio!=null,"empty-anchor world can author asset packs")
	app.asset_panel.pack_studio.close_button.pressed.emit()
	await settle()
	app.asset_panel.browser.back_button.pressed.emit()
	await settle()
	check(await app.apply_asset_choices({}, "original", {}, {}, app.render_settings, "wasteland") and app.pack_id=="wasteland","bare world can select and apply gameplay asset roles")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[2])) and app.pack_id=="wasteland","bare world pack choice persists on reimport")
	await app.apply_asset_choices({}, "original", {}, {}, app.render_settings, "default")
	print("R77 NAVIGATION: ",errors," errors / ",checks," checks")
	quit(errors)
