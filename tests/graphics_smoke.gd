extends SceneTree
const Graphics=preload("res://scripts/graphics_settings.gd")
const GraphicsPanel=preload("res://scripts/graphics_panel.gd")
var checks:=0
var errors:=0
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
func press(app:Node,key:Key)->void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	app._input(event)
func choose(panel:Control,key:String,index:int)->void:
	panel.fields[key].select(index)
	panel.fields[key].item_selected.emit(index)
func run()->void:
	root.size=Vector2i(1280,720)
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(1);return
	var app:Node=load("res://main.tscn").instantiate()
	var prefix:="user://r53-graphics-"+str(Time.get_ticks_usec())
	app.graphics_store.path=prefix+".cfg"
	app.rules_store.path=prefix+"-rules.cfg"
	app.asset_choices.path=prefix+"-assets.cfg"
	app.environment_store.path=prefix+"-env.cfg"
	app.audio_store.path=prefix+"-audio.cfg"
	root.add_child(app)
	await settle()
	check(app.graphics_config==Graphics.defaults() and is_equal_approx(root.scaling_3d_scale,1.0) and Engine.max_fps==0 and root.msaa_3d==Viewport.MSAA_DISABLED,"Fresh device preserves native scale, no cap and default AA")
	check(not FileAccess.file_exists(app.graphics_store.path),"Fresh device does not write preferences")
	var invalid:=Graphics.defaults()
	invalid.scale=5
	check(not app.graphics_store.write(invalid) and not app.graphics_store.apply(root,invalid),"Invalid scale rejected before touching runtime")
	var cfg:=ConfigFile.new()
	cfg.set_value("graphics","fps",99999)
	cfg.save(app.graphics_store.path)
	check(app.graphics_store.read()==Graphics.defaults(),"Malformed local values fall back to defaults")
	DirAccess.remove_absolute(app.graphics_store.path)
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(bytes),"Actual Studio world imported")
	if not is_instance_valid(app.current_world):quit(1);return
	var world:Node3D=app.current_world
	var snapshot:PackedScene=app.snapshot
	var sun:DirectionalLight3D=world.get_node("Sun")
	var distance:=sun.directional_shadow_max_distance
	var mode:=sun.directional_shadow_mode
	var shadows_enabled:=sun.shadow_enabled
	var env:Dictionary=app.environment_profile.duplicate(true)
	var render:Dictionary=app.render_settings.duplicate(true)
	var viewport_size:=root.size
	var player:Node=world.get_node("Player")
	check(app.graphics_button.visible and app.graphics_button.text=="Graphics","Graphics is directly accessible in Free Play")
	app.graphics_button.pressed.emit()
	await settle()
	var panel:Control=app.graphics_panel
	check(panel!=null and not app.navigation.visible and not player.enabled,"Graphics owns UI and pauses player")
	if panel==null:quit(1);return
	check(not panel.fields.has("vsync") and panel.find_child("VSyncBrowserControlled",true,false)==null,"Unsupported VSync does not expose a false setting")
	check(panel.upscaling.text=="Off · Native","No upscaling at native scale")
	root.size=Vector2i(1024,576)
	await settle()
	check(root.get_visible_rect().encloses(panel.get_global_rect()) and panel.get_global_rect().encloses(panel.apply_button.get_global_rect()),"Graphics panel fits compact viewport")
	root.size=viewport_size
	await settle()
	choose(panel,"scale",2)
	choose(panel,"msaa",1)
	choose(panel,"shadows",2)
	choose(panel,"fps",4)
	check(panel.draft.scale==75 and panel.upscaling.text.begins_with("Bilinear") and panel.pixel_note.text.contains("56%"),"Scale preset updates accurate pixel note")
	check(is_equal_approx(root.scaling_3d_scale,1.0) and not FileAccess.file_exists(app.graphics_store.path),"Draft changes are not silently applied or stored")
	press(app,KEY_F3)
	check(app.rules_panel==null and app.graphics_panel==panel,"Cannot open another editor on top")
	check(not app.save_editable_world(prefix+".hannesworld"),"Unapplied settings block save rather than leaking draft")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.graphics_panel==null and app.navigation.visible and player.enabled and app.snapshot==snapshot,"Cancel restores gameplay and committed scene")
	app.graphics_button.pressed.emit()
	panel=app.graphics_panel
	choose(panel,"scale",2)
	choose(panel,"msaa",1)
	choose(panel,"shadows",2)
	choose(panel,"fps",4)
	# Exercise the UI's actual Apply signal.
	panel.apply_button.pressed.emit()
	await settle()
	check(app.graphics_panel==null and app.graphics_config=={"scale":75,"msaa":2,"shadows":2048,"fps":120,"vsync":"default"},"Apply commits the exact local choices")
	check(is_equal_approx(root.scaling_3d_scale,.75) and root.scaling_3d_mode==Viewport.SCALING_3D_MODE_BILINEAR and root.msaa_3d==Viewport.MSAA_2X and Engine.max_fps==120,"Real root viewport and Engine properties changed")
	check(root.size==viewport_size,"Output/window size unchanged")
	check(app.graphics_store.read()==app.graphics_config,"Preferences round-trip through device-local ConfigFile")
	var fresh_viewport:=SubViewport.new()
	root.add_child(fresh_viewport)
	var fresh_store:=Graphics.new()
	fresh_store.path=app.graphics_store.path
	check(fresh_store.initialize(fresh_viewport)==app.graphics_config and is_equal_approx(fresh_viewport.scaling_3d_scale,.75) and fresh_viewport.msaa_3d==Viewport.MSAA_2X,"A fresh viewport restores saved settings at initialization")
	fresh_viewport.free()
	var world_path:=prefix+".hannesworld"
	check(app.save_editable_world(world_path),"Editable world saves with local display preferences active")
	var world_zip:=ZIPReader.new()
	var saved_ok:=world_zip.open(world_path)==OK
	if saved_ok:
		var settings:Variant=JSON.parse_string(world_zip.read_file("settings.json").get_string_from_utf8())
		saved_ok=settings is Dictionary and not settings.has("graphics") and not settings.has("fps") and not settings.has("msaa") and not settings.has("vsync") and not world_zip.get_files().has("graphics.cfg")
		world_zip.close()
	check(saved_ok,"Device settings are deliberately excluded from saved world archives")
	DirAccess.remove_absolute(world_path)
	check(app.snapshot==snapshot and app.current_world==world and app.environment_profile==env and app.render_settings==render,"World, atmosphere, and vegetation unchanged")
	check(sun.directional_shadow_max_distance==distance and sun.directional_shadow_mode==mode and sun.shadow_enabled==shadows_enabled,"Shadow resolution does not alter coverage or enabled state")
	# Reset previews only the draft; Escape cancels the draft.
	app.graphics_button.pressed.emit()
	panel=app.graphics_panel
	panel.reset_button.pressed.emit()
	check(panel.draft==Graphics.defaults() and is_equal_approx(root.scaling_3d_scale,.75),"Reset stages defaults only")
	press(app,KEY_ESCAPE)
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.graphics_panel==null and is_equal_approx(root.scaling_3d_scale,.75),"Escape discards reset")
	# All missions retain the same device settings and do not restart on close.
	for index in [1,2,3,4]:
		check(await app.select_game_mode(index),"Start mission %d"%index)
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		await settle()
		var mission:Node3D=app.active_mission()
		if mission==null:
			quit(1);return
		check(app.graphics_button.visible and is_equal_approx(root.scaling_3d_scale,.75),"Graphics and scale retained in mission %d"%index)
		var before_input:=mission.is_processing_input()
		var before_physics:=mission.is_physics_processing()
		var before_hud:bool=mission.hud.visible
		var before_enabled:bool=player.enabled
		app.graphics_button.pressed.emit()
		await settle()
		check(app.graphics_panel!=null and not mission.is_processing_input() and not mission.is_physics_processing() and not mission.hud.visible and not player.enabled,"Mission %d frozen behind graphics"%index)
		press(app,KEY_ESCAPE)
		await settle()
		check(app.graphics_panel==null and app.active_mission()==mission and mission.is_processing_input()==before_input and mission.is_physics_processing()==before_physics and mission.hud.visible==before_hud and player.enabled==before_enabled,"Mission %d restored without restart"%index)
	check(await app.select_game_mode(0),"Return to Free Play")
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	await settle()
	# Device settings are retained on world replacement.
	check(await app.import_studio_world(bytes) and is_equal_approx(root.scaling_3d_scale,.75),"World reimport retains graphics profile")
	app.graphics_button.pressed.emit()
	panel=app.graphics_panel
	panel.reset_button.pressed.emit()
	panel.apply_button.pressed.emit()
	await settle()
	check(app.graphics_config==Graphics.defaults() and is_equal_approx(root.scaling_3d_scale,1.0) and Engine.max_fps==0 and root.msaa_3d==Viewport.MSAA_DISABLED,"Apply reset restores native rendering, default AA and unlimited cap")
	check(app.graphics_store.read()==Graphics.defaults(),"Reset persists")
	# Desktop panel only exposes selectable VSync for a supporting display.
	var test_panel:=GraphicsPanel.new()
	root.add_child(test_panel)
	test_panel.configure(Graphics.defaults(),true)
	choose(test_panel,"vsync",2)
	check(test_panel.fields.has("vsync") and test_panel.draft.vsync=="off","Native supported display offers VSync control")
	test_panel.free()
	DirAccess.remove_absolute(app.graphics_store.path)
	print("R53 GRAPHICS: %d errors / %d checks"%[errors,checks])
	quit(1 if errors else 0)
